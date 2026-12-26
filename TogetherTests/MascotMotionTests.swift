import Foundation
import Testing
@testable import Together

struct MascotMotionTests {
    private let held = MascotPresentation(staticPose: .holding)
    private let writing = MascotPresentation(isTyping: true, staticPose: .holding)

    @Test func metalInputHasAlignedFloatVectors() {
        #expect(MemoryLayout<MascotFrame>.stride == 14 * MemoryLayout<SIMD4<Float>>.stride)
        #expect(MemoryLayout<MascotFrame>.offset(of: \MascotFrame.reactions) == 128)
        #expect(MemoryLayout<MascotFrame>.offset(of: \MascotFrame.moment) == 144)
        #expect(MemoryLayout<MascotFrame>.offset(of: \MascotFrame.touchJoy) == 208)
    }

    @Test func dailyGesturesGiveWayToInputFromTheCurrentPose() {
        for action in MascotIdleExpression.allCases where action.usesDailyPose {
            var motion = MascotMotion()
            motion.update(.init(expression: action.rawValue), at: 0)
            let t = Float(action.duration) * 0.46
            let before = motion.frame(at: t, size: 167, dark: false)
            #expect(before.moment.x == Float(action.rawValue) && before.moment.z == 1)
            motion.update(held, at: t)
            #expect(motion.frame(at: t, size: 167, dark: false).moment == before.moment)
            let after = motion.frame(at: t + 0.2, size: 167, dark: false)
            #expect(after.moment.z == 0 && after.hands.x > 0)
        }
    }

    @Test func pageGlanceHasInertiaAndCanReverseAtTouchSampleFrequency() {
        var motion = MascotMotion()
        motion.update(.init(), at: -1)
        for i in 0..<30 {
            let t = Float(i) / 120
            let before = motion.frame(at: t, size: 167, dark: false)
            motion.look(SIMD2(-0.65 - t, -0.85 + t), at: t, for: 0.45)
            let after = motion.frame(at: t, size: 167, dark: false)
            #expect(before.gaze == after.gaze && before.follow == after.follow)
            if i == 8 { #expect(after.gaze.x < after.follow.x) }
        }
        let tracking = motion.frame(at: 0.25, size: 167, dark: false)
        #expect(tracking.gaze.x < -0.7 && tracking.follow.x < -0.5)
        motion.look(SIMD2(0.7, 0.2), at: 0.25, for: 0.32)
        let reversed = motion.frame(at: 0.52, size: 167, dark: false)
        #expect(reversed.gaze.x > 0.65 && reversed.follow.x > 0.5)
    }

    @Test func aStillHugIsDistinctFromATapAndBackAndForthRubbing() {
        var motion = MascotMotion()
        motion.press(.zero, at: 0)
        #expect(motion.isTap(at: 0.1))
        #expect(!motion.isHug(at: 1.19))
        #expect(motion.isHug(at: 1.21))
        motion.release(at: 1.4, cancelled: true)
        #expect(!motion.isHug(at: 1.5))
        motion.press(.zero, at: 2)
        motion.press(SIMD2(0.65, 0), at: 2.3)
        motion.press(.zero, at: 2.6)
        #expect(!motion.isTap(at: 2.61))
        #expect(!motion.isHug(at: 3.5))
    }

    @Test func tapsRubsAndNavigationNeverLeaveAnOrphanedTouch() {
        var motion = MascotMotion()
        motion.update(.init(), at: 0)
        motion.press(.zero, at: 61)
        #expect(motion.isTap(at: 61.05))
        motion.release(at: 61.05)
        let wink = motion.frame(at: 61.3, size: 167, dark: false)
        #expect(wink.touchJoy.w == 1 && wink.touchState.y == 0 && wink.touchState.w == 0)
        motion.press(SIMD2(-0.8, 0), at: 61.4)
        for i in 1...8 {
            motion.press(SIMD2(i.isMultiple(of: 2) ? 0.9 : -0.9, 0.1), at: 61.4 + Float(i) / 30)
        }
        #expect(!motion.isTap(at: 61.7))
        let rubbed = motion.frame(at: 61.72, size: 167, dark: false)
        #expect(rubbed.touchBody.w > 0.8)
        motion.update(held, at: 61.72)
        #expect(motion.frame(at: 61.72, size: 167, dark: false).touchJoy.w == rubbed.touchJoy.w)
        let editor = motion.frame(at: 62.2, size: 125, dark: false)
        #expect(editor.touchJoy == .zero && editor.hands.x == 1)
    }

    @Test func flicksThePencilOnlyAfterSustainedWriting() {
        for duration: Float in [2, 9] {
            var motion = MascotMotion()
            motion.update(.init(isTyping: true, staticPose: .holding), at: 0)
            motion.update(held, at: duration)
            let flick = motion.frame(at: duration + 0.34, size: 125, dark: false)
            #expect((flick.moment.w > 0.9) == (duration == 9))
            motion.update(.init(isTyping: true, staticPose: .holding), at: duration + 0.35)
            #expect(motion.frame(at: duration + 0.65, size: 125, dark: false).moment.w == 0)
        }
    }

    @Test func eyesLeadTheHandsAndTypingDoesNotRestartOnEachKey() {
        var motion = MascotMotion()
        motion.update(held, at: 0)
        let pickup = motion.frame(at: 0.05, size: 125, dark: false)
        #expect(pickup.activity.x > 0)
        #expect(pickup.hands.x == 0)
        motion.update(writing, at: 1)
        motion.update(writing, at: 1.62)
        let stroke = motion.frame(at: 2.5, size: 125, dark: true)
        #expect(stroke.clocks.x == 1.5)
        #expect(stroke.canvas.y == 1)
        #expect(stroke.hands.x == 1 && stroke.hands.y == 1)
        motion.update(held, at: 2.5)
        let paused = motion.frame(at: 2.71, size: 125, dark: true)
        #expect(paused.activity.y == 0)
        #expect(paused.canvas.z > 0 && paused.canvas.z < 1)
        let lifted = motion.frame(at: 3, size: 125, dark: true)
        #expect(lifted.canvas.z == 1 && lifted.hands.x == 1 && lifted.hands.y == 0)
        motion.update(writing, at: 3.1)
        #expect(motion.frame(at: 3.1, size: 125, dark: true).clocks.x == 0)
    }

    @Test(arguments: [Float(0.04), 0.16, 0.32, 0.6])
    func cancelReturnPreservesBothHandsAndCatchesThePencil(after delay: Float) {
        var motion = MascotMotion()
        motion.update(held, at: 0)
        motion.update(.init(), at: 1)
        let time = 1 + delay
        let before = motion.frame(at: time, size: 167, dark: true)
        motion.update(held, at: time, recoverPen: true)
        let after = motion.frame(at: time, size: 167, dark: true)
        #expect(before.activity == after.activity && before.hands == after.hands)
        if before.hands.x > 0 {
            #expect(before.beats.z == after.beats.z)
            #expect(before.canvas.z == after.canvas.z)
        }
        let dip = motion.frame(at: time + 0.22, size: 167, dark: true)
        #expect(dip.reactions.w > 0.99)
        let caught = motion.frame(at: time + 0.51, size: 167, dark: true)
        #expect(caught.hands.x == 1 && caught.reactions.w == 0)
    }

    @Test func theOverdueReminderEndsEvenWhenTheCapsuleStays() {
        var motion = MascotMotion()
        let concern = MascotPresentation(staticPose: .concerned)
        motion.update(concern, at: 0, wipeSweat: true)
        #expect(motion.frame(at: 0.9, size: 167, dark: false).activity.z == 1)
        let relaxed = motion.frame(at: 2.8, size: 167, dark: false)
        #expect(relaxed.activity.z == 0 && relaxed.hands.z == 0)
        motion.update(.init(expression: MascotIdleExpression.curious.rawValue, staticPose: .concerned), at: 7)
        let curious = motion.frame(at: 7.4, size: 167, dark: false)
        #expect(curious.gaze.z == 1 && curious.activity.z == 0)
    }

    @Test func returningToAnExistingOverdueStateDoesNotReplayTheDrop() {
        var motion = MascotMotion()
        let concern = MascotPresentation(staticPose: .concerned)
        motion.update(concern, at: 0, wipeSweat: true)
        motion.update(concern, at: 0.45)
        #expect(motion.frame(at: 0.78, size: 167, dark: false).clocks.y == 0.78)
        motion.update(held, at: 0.9)
        motion.update(concern, at: 2)
        #expect(motion.frame(at: 2.7, size: 167, dark: false).clocks.y > 3)
        motion.update(.init(), at: 3)
        motion.update(concern, at: 4, wipeSweat: true)
        #expect(motion.frame(at: 4.5, size: 167, dark: false).clocks.y == 0.5)
    }

    @Test func countFollowsTheFloatingNumberOnceAndSharesTheCooldown() {
        var policy = MascotBehaviorState()
        policy.updateContext(.init(isVisible: true), at: 0)
        policy.setPlaybackAllowed(true, at: 0)
        #expect(policy.requestFeedback(.count, at: 0) == true)
        var motion = MascotMotion()
        motion.update(policy.presentation(at: 0), at: 0)
        let low = motion.frame(at: 0.32, size: 167, dark: false)
        motion.update(policy.presentation(at: 0.4), at: 0.4)
        let high = motion.frame(at: 0.64, size: 167, dark: false)
        #expect(low.gaze.x < 0 && low.gaze.y < high.gaze.y)
        #expect(high.reactions.y > 0.99 && high.accent.y == 0)
        #expect(policy.presentation(at: 1.08).feedback == nil)
        #expect(policy.requestFeedback(.celebrate, at: 1.5) == false)
        #expect(policy.requestFeedback(.relief, at: 3.99) == false)
        #expect(policy.requestFeedback(.relief, at: 4) == true)
        motion.update(policy.presentation(at: 4), at: 4)
        let sigh = motion.frame(at: 4.49, size: 167, dark: false)
        #expect(sigh.reactions.z > 0.99 && sigh.reactions.y == 0 && sigh.accent.y == 0)
        #expect(policy.presentation(at: 5.24).feedback == nil)
    }

    @Test func reliefRequiresAnIdleVisibleSurface() {
        var policy = MascotBehaviorState()
        policy.setPlaybackAllowed(true, at: 0)
        #expect(policy.requestFeedback(.relief, at: 0) == false)
        policy.updateContext(.init(isVisible: true, hasOverdueTasks: true), at: 1)
        #expect(policy.requestFeedback(.relief, at: 1) == false)
        #expect(policy.requestFeedback(.count, at: 1) == true)
        policy.updateContext(.init(isVisible: true, isEditing: true), at: 1.2)
        #expect(policy.presentation(at: 1.2).feedback == nil)
        #expect(policy.requestFeedback(.count, at: 6) == false)
        policy.setPlaybackAllowed(false, at: 7)
        policy.updateContext(.init(isVisible: true), at: 8)
        #expect(policy.requestFeedback(.relief, at: 8) == false)
    }

    @Test func oneShotEventsSettleBeforeTheirPolicyWindowCloses() {
        for kind in [MascotFeedback.Kind.acknowledge, .celebrate] {
            var motion = MascotMotion()
            motion.update(.init(feedback: .init(id: UUID(), kind: kind)), at: 0)
            let middle = motion.frame(at: 0.38, size: 167, dark: false)
            #expect(middle.accent.x + middle.accent.y == 1)
            let end = motion.frame(at: Float(kind.duration), size: 167, dark: false)
            #expect(end.accent.x + end.accent.y < 0.0001)
            motion.update(.init(), at: Float(kind.duration))
            let next = motion.frame(at: Float(kind.duration) + 0.01, size: 167, dark: false)
            #expect(next.accent.x == 0 && next.accent.y == 0)
        }
    }
}

struct MascotTheatreTests {
    @Test func storiesShareOneClockAndTheMirrorUsesTwoViewports() throws {
        var start = 0
        for story in MascotStory.allCases {
            let segment = story.segment
            #expect(segment.first == start)
            #expect((0..<segment.length).contains(segment.poster))
            start += segment.length
        }
        #expect(MascotPerformance.film.duration == 33)
        #expect(MascotPerformance.story(.mirror).duration == 12.8)
        for story in [MascotStory.flower, .butterfly] {
            let local = story.frames(at: 0, side: 300, dark: true).0
            let film = MascotPerformance.film.frames(at: Float(story.segment.first) / 30, side: 300, dark: true).0
            #expect(abs(local.canvas.w - film.canvas.w) < 0.0001)
            #expect(local.canvas.z == 3 && local.canvas.w > 0)
        }
        let pair = MascotPerformance.story(.mirror).frames(at: 4, side: 320, dark: true)
        let right = try #require(pair.1)
        #expect(pair.0.canvas.w == right.canvas.w)
        #expect(pair.0.canvas.y == 0 && right.canvas.y == 1 && right.beats.z == 320)
    }

    @Test func pauseAndBackgroundTimeNeverAdvanceOrReplayTheStory() {
        var clock = MascotTheatreClock()
        clock.setActive(true, at: 1)
        clock.play(.film, at: 2)
        clock.togglePause(at: 4)
        clock.setActive(false, at: 9)
        clock.setActive(true, at: 40)
        #expect(clock.elapsed(40) == 2 && !clock.advancing)
        clock.togglePause(at: 45)
        clock.setActive(false, at: 48)
        #expect(clock.elapsed(100) == 5)
        clock.setActive(true, at: 120)
        clock.finishIfNeeded(at: 147.99)
        #expect(clock.advancing)
        clock.finishIfNeeded(at: 148)
        #expect(clock.ended && clock.elapsed(160) == 33)
        clock.togglePause(at: 180)
        #expect(clock.advancing && clock.elapsed(180) == 0)
    }

    @Test func tapRubReleaseAndInterruptedContactUseDifferentResponses() {
        var touch = MascotTouch()
        func frame(_ time: Float) -> MascotFrame { touch.frame(at: time, size: 400, dark: false) }
        #expect(frame(7).activity.w == 1)
        touch.touch(SIMD2(-0.4, -0.6), at: 7)
        touch.release(at: 7.1)
        let tap = frame(7.3)
        #expect(tap.activity.y == 0 && tap.activity.z == -1 && tap.hands.y > 0)
        for i in 0...8 {
            touch.touch(SIMD2(i.isMultiple(of: 2) ? -0.6 : 0.6, -0.4), at: 9 + Float(i) * 0.1)
        }
        #expect(touch.held && frame(9.8).hands.x == 1)
        touch.release(at: 9.9)
        #expect(frame(10).activity.y == 1)
        touch.touch(.zero, at: 15)
        touch.cancel(at: 15.6)
        #expect(!touch.held && frame(15.7).activity.w == 0 && frame(15.7).activity.x > 5)
        #expect(frame(23).activity.w == 1)
    }
}

#if canImport(UIKit)
import UIKit

@MainActor
struct MascotRuntimeTests {
    @Test func wipingIsOncePerObservedOverduePeriod() throws {
        let runtime = MascotRuntime()
        let waiting = MascotPresentation(mode: 2, isPlaying: true, staticPose: .concerned)
        let sample = try #require(runtime.canvas.sample)
        runtime.synchronize(waiting, isDark: false)
        runtime.display(true)
        #expect(sample(CACurrentMediaTime(), 167).0.clocks.y < 1)
        runtime.display(false)
        runtime.synchronize(waiting, isDark: true)
        runtime.display(true)
        let resumed = sample(CACurrentMediaTime(), 167).0
        #expect(resumed.clocks.y >= 3 && resumed.canvas.y == 1)
        runtime.synchronize(.init(isPlaying: true), isDark: true)
        runtime.display(true)
        runtime.observeNoOverdueTasks()
        runtime.synchronize(waiting, isDark: true)
        runtime.display(true)
        #expect(sample(CACurrentMediaTime(), 167).0.clocks.y < 1)
    }

    @Test func staticModeDoesNotLoadMetalOrReplayASkippedReaction() throws {
        let runtime = MascotRuntime()
        runtime.synchronize(.init(mode: 2, staticPose: .concerned), isDark: false)
        runtime.display(true)
        #expect(runtime.canvas.metalView == nil && !runtime.canvas.fallback.isHidden)
        runtime.synchronize(.init(mode: 2, isPlaying: true, staticPose: .concerned), isDark: false)
        runtime.display(true)
        let sample = try #require(runtime.canvas.sample)
        #expect(sample(CACurrentMediaTime(), 167).0.clocks.y >= 3)
        let event = MascotFeedback(id: UUID(), kind: .celebrate)
        runtime.display(false, underneathConfirmation: true)
        runtime.synchronize(.init(isPlaying: true, feedback: event), isDark: false)
        runtime.display(true)
        #expect(sample(CACurrentMediaTime() + 0.39, 167).0.accent.y == 0)
    }

    @Test func restoredEditorStartsWithBothHandsAlreadyOnScreen() throws {
        let runtime = MascotRuntime()
        runtime.synchronize(.init(mode: 1, isPlaying: true, staticPose: .holding), isDark: false)
        runtime.display(true)
        let sample = try #require(runtime.canvas.sample)
        let frame = sample(CACurrentMediaTime(), 125).0
        #expect(frame.hands.x == 1 && frame.beats.z > 1)
        #expect(frame.hands.y == 0 && frame.reactions.w == 0)
    }
}
#endif
