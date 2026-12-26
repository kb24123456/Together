import CoreGraphics
import Foundation
import Observation

/// Positive travel reveals the attributes on the trailing edge.
nonisolated enum TaskSwipeMotion {
    static let width: CGFloat = 108

    static func accepts(x: CGFloat, y: CGFloat, open: Bool, trailing: Bool, customLeading: Bool) -> Bool {
        guard abs(x) > 1.4 * abs(y) else { return false }
        return open || (x < 0 ? trailing : customLeading)
    }

    static func travel(_ distance: CGFloat) -> CGFloat {
        guard distance > width else { return max(0, distance) }
        return width + 8 * tanh((distance - width) / 48)
    }

    // Slow drags stay close to the finger. Fast pans converge on the same
    // critically damped response regardless of the recognizer's peak speed.
    static let settleDuration = 0.44
    static let settleBounce = 0.22

    static func dragDuration(velocity: CGFloat) -> Double {
        let t = min(1, max(0, (Double(abs(velocity)) - 160) / 640))
        return 0.11 + (settleDuration - 0.11) * t * t * (3 - 2 * t)
    }

    static func settlesOpen(distance: CGFloat, velocity: CGFloat) -> Bool {
        let projected = distance + min(65, max(-65, velocity * 0.11))
        return distance > 0 && projected >= width * 0.47
    }
}

nonisolated struct TaskSwipePresentation: Equatable {
    nonisolated enum Activation: Equatable, Sendable {
        case follow(Bool), urgent(Bool)

        var isFlag: Bool {
            if case .urgent = self { return true }
            return false
        }
    }

    let id: UUID
    var leading = false
    var activation: Activation? = nil

    mutating func activate(_ action: Activation) -> Bool {
        guard !leading, activation == nil else { return false }
        activation = action
        return true
    }
}

/// The container observes whether a tray is open. Rows observe just their
/// own ID, including when a second row takes over during a reverse drag.
@MainActor @Observable
final class TaskSwipeSelection {
    @ObservationIgnored private var current: TaskSwipePresentation?
    private(set) var isPresented = false

    subscript(id: UUID) -> TaskSwipePresentation? {
        access(keyPath: \.[id])
        return current?.id == id ? current : nil
    }

    func set(_ next: TaskSwipePresentation?) {
        guard current != next else { return }
        if let previous = current?.id, previous != next?.id {
            withMutation(keyPath: \.[previous]) { current = nil }
        }
        if let next {
            withMutation(keyPath: \.[next.id]) { current = next }
        }
        isPresented = next != nil
    }

    func dismissOnTap() {
        if current?.activation == nil { set(nil) }
    }
}

nonisolated extension TaskSwipeMotion {
    // The 44pt hit areas straddle the tray's center, with a 6pt gap.
    static let gap: CGFloat = 6
    static let hit: CGFloat = 44
    static let ballInset = (width + hit + gap) / 2
    static let flagInset = width - ballInset
    static let ballDiameter: CGFloat = 26
    static let flagCanvas: CGFloat = 30
    static let titleFlagWidth: CGFloat = 17
    static let badgeCenterCorrection = (ballDiameter - titleFlagWidth) / 2
    static let launchDelay = 0.12
    static let rowDuration = 0.36
    static let flightDuration = 0.40
    static let totalDuration = 0.62
    static let eyeCloseDuration = 0.09
    static let dotTime = 0.34
    static let departureDuration = 0.38
    static let unfollowReturnDelay = totalDuration - rowDuration

    nonisolated struct Departure {
        let squash: CGFloat
        let lift: CGFloat
        let scale: CGFloat
        let opacity: CGFloat

        init(progress: CGFloat) {
            let t = min(1, max(0, progress)) * departureDuration
            func ease(_ start: CGFloat, _ end: CGFloat) -> CGFloat {
                let u = min(1, max(0, (t - start) / (end - start)))
                return u * u * (3 - 2 * u)
            }
            let release = ease(eyeCloseDuration, 0.17)
            let shrink = ease(0.17, dotTime)
            squash = ease(0, eyeCloseDuration) - release
            lift = release - shrink
            scale = 1 + 0.08 * lift - (1 - 3 / ballDiameter) * shrink
            opacity = 1 - ease(dotTime, departureDuration)
        }
    }

    // Both views share the title's vertical alignment guide, independent of notes.
    static func landingX(row: CGRect, marker: CGRect, rightToLeft: Bool, flag: Bool = false) -> CGFloat {
        let inset = flag ? flagInset : ballInset
        let startX = rightToLeft ? row.minX + inset : row.maxX - inset
        return marker.midX - startX
    }

    // The row's interpolated travel is the only timeline. At partial widths
    // the ball moves in from the trailing side to stay clear of the title.
    nonisolated struct Reveal {
        let scale: CGFloat
        let opacity: CGFloat
        let offset: CGFloat

        init(travel: CGFloat, flag: Bool, reduced: Bool = false) {
            let start = reduced
                ? (flag ? flagInset + flagCanvas / 2 : ballInset + ballDiameter / 2)
                : (flag ? flagInset + 6 : ballInset - ballDiameter / 2)
            let progress = min(1, max(0, (travel - start) / (width - start)))
            let fade = min(1, progress * 1.6)
            opacity = fade * fade * (3 - 2 * fade)
            // Only actual overtravel can enlarge the icon beyond its resting
            // size. Reversing from rest immediately shrinks both icons.
            let excess = min(0.035, max(0, travel - width) * 0.014)
            scale = reduced ? 1 : 0.22 + 0.78 * progress * progress * (2 - progress) + excess
            offset = flag || reduced ? 0 : 18 * (1 - progress)
        }
    }

    static func reservesTitleSlot(
        action: TaskSwipePresentation.Activation?, followed: Bool, travel: CGFloat, reduced: Bool = false
    ) -> Bool {
        // A follow tap reserves the destination before the optimistic write arrives.
        // Reopening an already followed row must not show two balls either.
        if action?.isFlag == true { return false }
        return action == .follow(true) || (followed && Reveal(travel: travel, flag: false, reduced: reduced).opacity > 0)
    }

    nonisolated enum Feedback: Equatable, Sendable {
        case idle, reduced, awaitingTarget, flying, shrinking

        init(action: TaskSwipePresentation.Activation?, followed: Bool, urgent: Bool = false, hasTarget: Bool, reduced: Bool) {
            guard let action else { self = .idle; return }
            if reduced { self = .reduced }
            else if action == .follow(false) || action == .urgent(false) { self = .shrinking }
            else { self = (action.isFlag ? urgent : followed) && hasTarget ? .flying : .awaitingTarget }
        }
    }
}
