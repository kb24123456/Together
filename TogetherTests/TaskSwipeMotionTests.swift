import CoreGraphics
import Foundation
import SwiftUI
import Testing
import Synchronization
@testable import Together

struct TaskSwipeMotionTests {
    @MainActor @Test func swipeInvalidatesOnlyPreviousAndCurrentRows() {
        let selection = TaskSwipeSelection()
        let a = UUID(), b = UUID(), unrelated = UUID()
        let updates = Mutex<[UUID]>([])
        func observe(_ id: UUID) {
            withObservationTracking {
                _ = selection[id]
            } onChange: { updates.withLock { $0.append(id) } }
        }
        observe(a)
        observe(b)
        observe(unrelated)
        selection.set(nil)
        selection.set(.init(id: a))
        #expect(updates.withLock { $0 } == [a])
        observe(a)
        selection.set(.init(id: a))
        selection.set(.init(id: b))
        #expect(updates.withLock { $0 } == [a, a, b])
        #expect(selection[a] == nil && selection[b]?.id == b)
        observe(b)
        selection.set(.init(id: b, activation: .urgent(true)))
        selection.dismissOnTap()
        #expect(selection.isPresented && selection[b]?.activation == .urgent(true))
        #expect(updates.withLock { $0 } == [a, a, b, b])
        selection.set(nil)
        #expect(!selection.isPresented && selection[b] == nil)
        selection.set(.init(id: a, leading: true))
        selection.dismissOnTap()
        #expect(!selection.isPresented && selection[a] == nil)
    }

    @Test func nativeRightSwipeAndVerticalScrollRemainAvailable() {
        func accepts(_ x: CGFloat, _ y: CGFloat, open: Bool = false, trailing: Bool = true,
                     legacy: Bool = false) -> Bool {
            TaskSwipeMotion.accepts(x: x, y: y, open: open, trailing: trailing, customLeading: legacy)
        }
        #expect(accepts(-100, 10))
        #expect(!accepts(100, 10))
        #expect(accepts(100, 10, open: true))
        #expect(!accepts(-100, 10, trailing: false))
        #expect(accepts(100, 10, trailing: false, legacy: true))
        for x: CGFloat in [-100, 0, 100] {
            #expect(!accepts(x, 100))
            #expect(!accepts(x, -100, open: true, legacy: true))
        }
    }

    @Test func dragTracksFingerThenLimitsOvertravel() {
        let width = TaskSwipeMotion.width
        #expect(TaskSwipeMotion.travel(-40) == 0)
        for x in 0...Int(width) {
            #expect(TaskSwipeMotion.travel(CGFloat(x)) == CGFloat(x))
        }
        let extra = TaskSwipeMotion.travel(width + 20)
        #expect(extra > width && extra < width + 20)
        #expect(TaskSwipeMotion.travel(1000) <= width + 16)
    }

    @Test func shortFlicksReversalsAndLongDragsOnlySettle() {
        #expect(!TaskSwipeMotion.settlesOpen(distance: 24, velocity: 0))
        #expect(TaskSwipeMotion.settlesOpen(distance: 24, velocity: 520))
        #expect(TaskSwipeMotion.settlesOpen(distance: 82, velocity: 0))
        #expect(!TaskSwipeMotion.settlesOpen(distance: 82, velocity: -520))
        #expect(!TaskSwipeMotion.settlesOpen(distance: -10, velocity: 1200))
        #expect(TaskSwipeMotion.settlesOpen(distance: 800, velocity: 0))
    }

    @Test func fastSwipesShareDampingAndSettleWithOneSmallRebound() {
        let fast = TaskSwipeMotion.dragDuration(velocity: -800)
        #expect(fast == TaskSwipeMotion.settleDuration)
        #expect(TaskSwipeMotion.dragDuration(velocity: 8_000) == fast)
        #expect(TaskSwipeMotion.dragDuration(velocity: 0) < TaskSwipeMotion.dragDuration(velocity: 400))
        #expect(TaskSwipeMotion.dragDuration(velocity: -400) < fast)
        let spring = Spring(duration: fast, bounce: TaskSwipeMotion.settleBounce)
        for hz in [60, 120] {
            let samples = (0...hz).map { step in
                spring.value(fromValue: 0.0, toValue: Double(TaskSwipeMotion.width),
                             initialVelocity: 0, time: Double(step) / Double(hz))
            }
            let peak = samples.max() ?? 0
            #expect(peak > TaskSwipeMotion.width && peak < TaskSwipeMotion.width + 3)
            #expect(abs(samples[hz] - TaskSwipeMotion.width) < 0.01)
            for flag in [false, true] {
                let icons = samples.map { TaskSwipeMotion.Reveal(travel: $0, flag: flag) }
                #expect(icons.filter { $0.opacity > 0 && $0.scale < 1 }.count >= hz / 10)
                #expect(icons.contains { $0.scale > 1 })
                #expect(icons.allSatisfy { $0.scale <= 1.035 })
            }
        }
    }

    @Test func onlyOneActivationPerReveal() {
        let id = UUID()
        var leading = TaskSwipePresentation(id: id, leading: true)
        let blocked = leading.activate(.follow(true))
        #expect(!blocked)
        for action: TaskSwipePresentation.Activation in [.follow(true), .follow(false), .urgent(true), .urgent(false)] {
            var shown = TaskSwipePresentation(id: id)
            let accepted = [action, action, .urgent(true), .follow(false)].map { shown.activate($0) }
            #expect(accepted == [true, false, false, false])
            #expect(shown.activation == action)
        }
    }
}

extension TaskSwipeMotionTests {
    @Test func revealIsStaggeredAndRetractionOnlyShrinksAndFades() {
        typealias Reveal = TaskSwipeMotion.Reveal
        #expect(Reveal(travel: 55, flag: true).opacity > 0)
        #expect(Reveal(travel: 55, flag: false).opacity == 0)
        for flag in [true, false] {
            let inset = flag ? TaskSwipeMotion.flagInset : TaskSwipeMotion.ballInset
            let radius = (flag ? TaskSwipeMotion.flagCanvas : TaskSwipeMotion.ballDiameter) / 2
            let rest = Reveal(travel: TaskSwipeMotion.width, flag: flag)
            #expect(rest.scale == 1 && rest.opacity == 1 && rest.offset == 0)
            var previous = rest
            for travel in stride(from: TaskSwipeMotion.width, through: 0, by: -0.5) {
                let icon = Reveal(travel: travel, flag: flag)
                #expect(icon.scale <= previous.scale && icon.opacity <= previous.opacity)
                if icon.opacity > 0 {
                    #expect(inset - icon.offset + radius * icon.scale <= travel)
                }
                previous = icon
            }
            #expect(previous.opacity == 0)
        }
    }

    @Test func reducedMotionUsesOnlyOpacityAndPreservesTheFollowSlot() {
        for travel: CGFloat in [0, 40, 70, 94, 108, 116] {
            for flag in [false, true] {
                let icon = TaskSwipeMotion.Reveal(travel: travel, flag: flag, reduced: true)
                #expect(icon.scale == 1 && icon.offset == 0)
                if !flag {
                    let reserved = TaskSwipeMotion.reservesTitleSlot(
                        action: nil, followed: true, travel: travel, reduced: true
                    )
                    #expect(reserved == (icon.opacity > 0))
                }
            }
        }
    }

    @Test func markerAndSwipeBallMeetAcrossTitleLengthsAndWritingDirections() {
        #expect(TaskSwipeMotion.ballInset == 79)
        let diameter = TaskSwipeMotion.ballDiameter
        #expect(diameter == 26)
        #expect(TaskSwipeMotion.flagCanvas == 30)
        #expect(TaskSwipeMotion.hit >= max(diameter, TaskSwipeMotion.flagCanvas))
        for width: CGFloat in [258, 338, 370, 780] {
            for height: CGFloat in [44, 68, 128] {
                for rtl in [false, true] {
                    let row = CGRect(x: -170, y: -11, width: width, height: height)
                    for position: CGFloat in [68, width / 2, width - diameter / 2] {
                        let marker = CGRect(x: row.minX + position - diameter / 2, y: 3, width: diameter, height: diameter)
                        let move = TaskSwipeMotion.landingX(row: row, marker: marker, rightToLeft: rtl)
                        let source = rtl ? row.minX + 79 : row.maxX - 79
                        #expect(source + move == marker.midX)
                        let shifted = TaskSwipeMotion.landingX(
                            row: row.offsetBy(dx: -108, dy: 450), marker: marker.offsetBy(dx: -108, dy: 450),
                            rightToLeft: rtl
                        )
                        #expect(shifted == move)
                    }
                }
            }
        }
    }

    @Test func titleMarkerYieldsToTheButtonForTheEntireFlight() {
        for distance: CGFloat in [0, 45, 90, 108, 120] {
            #expect(TaskSwipeMotion.reservesTitleSlot(action: .follow(true), followed: false, travel: distance))
            #expect(TaskSwipeMotion.reservesTitleSlot(action: .follow(true), followed: true, travel: distance))
            #expect(!TaskSwipeMotion.reservesTitleSlot(action: nil, followed: false, travel: distance))
            let showingButton = TaskSwipeMotion.Reveal(travel: distance, flag: false).opacity > 0
            #expect(TaskSwipeMotion.reservesTitleSlot(action: nil, followed: true, travel: distance) == showingButton)
        }
        #expect(!TaskSwipeMotion.reservesTitleSlot(action: nil, followed: true, travel: 0))
    }

    @Test func flightRequiresBothTheFollowChangeAndTheMeasuredSlot() {
        typealias Feedback = TaskSwipeMotion.Feedback
        for followed in [false, true] {
            for ready in [false, true] {
                func phase(_ action: TaskSwipePresentation.Activation?, reduced: Bool = false) -> Feedback {
                    Feedback(action: action, followed: followed, hasTarget: ready, reduced: reduced)
                }
                #expect(phase(nil) == .idle)
                #expect(phase(.follow(true)) == (followed && ready ? .flying : .awaitingTarget))
                #expect(phase(.follow(true), reduced: true) == .reduced)
                #expect(phase(.follow(false)) == .shrinking)
                #expect(phase(.follow(false), reduced: true) == .reduced)
                #expect(phase(.urgent(false)) == .shrinking)
                #expect(phase(.urgent(true)) == .awaitingTarget)
                #expect(phase(.urgent(false), reduced: true) == .reduced)
                #expect(phase(.urgent(true), reduced: true) == .reduced)
                let phaseWithFlag = Feedback(action: .urgent(true), followed: followed, urgent: true,
                                             hasTarget: ready, reduced: false)
                #expect(phaseWithFlag == (ready ? .flying : .awaitingTarget))
            }
        }
        #expect(TaskSwipeMotion.rowDuration <= TaskSwipeMotion.flightDuration)
        #expect(TaskSwipeMotion.launchDelay + TaskSwipeMotion.flightDuration < TaskSwipeMotion.totalDuration)
    }

    @Test func adjacentBadgeTargetsSplitInTheGapAndContainBothIcons() {
        let flag = TaskSwipeMotion.titleFlagWidth
        let ball = TaskSwipeMotion.ballDiameter
        let gap = TaskSwipeMotion.gap
        let hit = TaskSwipeMotion.hit
        let split = (flag + gap + ball) / 2 - TaskSwipeMotion.badgeCenterCorrection
        #expect(split == flag + gap / 2)
        #expect(split - hit <= 0)
        #expect(split + hit >= flag + gap + ball)
        #expect(hit >= 44)
    }

    @Test func flagUsesItsOwnButtonAndLeavesTheFollowBadgeInTheTitle() {
        for rtl in [false, true] {
            for width: CGFloat in [258, 338, 780] {
                let row = CGRect(x: -108, y: 30, width: width, height: 70)
                for x: CGFloat in [58, width / 2, width - 45] {
                    let marker = CGRect(x: row.minX + x, y: 10, width: 15, height: 16)
                    let move = TaskSwipeMotion.landingX(row: row, marker: marker, rightToLeft: rtl, flag: true)
                    let start = rtl ? row.minX + 29 : row.maxX - 29
                    #expect(start + move == marker.midX)
                }
            }
        }
        for urgent in [false, true] {
            #expect(!TaskSwipeMotion.reservesTitleSlot(action: .urgent(urgent), followed: true, travel: 108))
        }
    }

    @Test func unfollowSpringsOnceThenShrinksToADotBeforeFading() {
        func pose(_ seconds: CGFloat) -> TaskSwipeMotion.Departure {
            .init(progress: seconds / TaskSwipeMotion.departureDuration)
        }
        #expect(pose(0).scale == 1)
        #expect(pose(0.09).scale == 1)
        #expect(pose(0.09).squash == 1 && pose(0.09).lift == 0)
        #expect(pose(0.17).squash == 0 && pose(0.17).lift == 1)
        #expect(pose(0.34).lift == 0)
        #expect(abs(pose(0.17).scale - 1.08) < 0.001)
        #expect(abs(pose(0.34).scale * TaskSwipeMotion.ballDiameter - 3) < 0.001)
        #expect(pose(0.34).opacity == 1)
        #expect(abs(pose(0.36).opacity - 0.5) < 0.001)
        #expect(pose(0.38).opacity == 0)
        let samples = (170...380).map { pose(CGFloat($0) / 1000) }
        #expect(zip(samples, samples.dropFirst()).allSatisfy {
            $0.scale >= $1.scale && $1.scale > 0 && $0.opacity >= $1.opacity
        })
    }

    @Test func unfollowKeepsTheTrayAliveUntilTheBallIsGoneAndTheRowHasReturned() {
        #expect(TaskSwipeMotion.unfollowReturnDelay > TaskSwipeMotion.departureDuration / 2)
        #expect(TaskSwipeMotion.unfollowReturnDelay < TaskSwipeMotion.departureDuration)
        #expect(TaskSwipeMotion.departureDuration < TaskSwipeMotion.totalDuration)
        #expect(TaskSwipeMotion.unfollowReturnDelay + TaskSwipeMotion.rowDuration <= TaskSwipeMotion.totalDuration)
    }
}
