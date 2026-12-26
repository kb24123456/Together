import Foundation

/// Only the visible count waits for the light. The draft and accessibility
/// value always reflect the latest edit, including any failed write rollback.
nonisolated struct SubtaskMotion {
    static let impact = 0.626
    static let sweep = 0.313

    struct Tap: Identifiable, Equatable {
        let id = UUID()
        let subtask: UUID
        let started: ContinuousClock.Instant
        let isLast: Bool
        var landed = false
    }

    private(set) var taps: [Tap] = []
    private(set) var impact: UUID?

    var celebrates: Bool {
        taps.contains { $0.id == impact && $0.isLast }
    }

    mutating func record(
        _ id: UUID, completed: Bool, isLast: Bool = false, now: ContinuousClock.Instant = .now
    ) {
        taps.removeAll { $0.subtask == id }
        if completed {
            taps.append(Tap(subtask: id, started: now, isLast: isLast))
        } else {
            // Undo must never retrigger an earlier impact.
            impact = nil
        }
    }

    mutating func land(_ token: UUID) {
        guard let index = taps.firstIndex(where: { $0.id == token }) else { return }
        taps[index].landed = true
        impact = token
    }

    mutating func finish(_ token: UUID) {
        taps.removeAll { $0.id == token }
        if impact == token { impact = nil }
    }

    /// A sync, deletion or rollback can invalidate an in-flight tap.
    func valid(for completed: Set<UUID>) -> Self {
        guard !taps.isEmpty else { return self }
        var valid = self
        valid.taps.removeAll { !completed.contains($0.subtask) }
        if valid.taps.count != taps.count { valid.impact = nil }
        return valid
    }

    func count(completed: Int) -> Int {
        max(0, completed - taps.count { !$0.landed })
    }

    /// Predict the arc endpoint at impact when a second tap overlaps the
    /// first sweep. Each edit contributes at most one unit.
    func landing(for tap: Tap, completed: Int, total: Int) -> Double {
        guard total > 0 else { return 0 }
        var units = Double(completed - taps.count)
        for previous in taps {
            if previous.id == tap.id { break }
            let delta = previous.started.duration(to: tap.started).components
            let seconds = Double(delta.seconds) + Double(delta.attoseconds) * 1e-18
            let t = min(1, max(0, seconds / Self.sweep))
            units += t * t * (3 - 2 * t)
        }
        return min(1, max(0, units / Double(total)))
    }

    static func visibleArc(_ fraction: Double) -> Double {
        func ease(_ a: Double, _ b: Double) -> Double {
            let t = min(1, max(0, (fraction - a) / (b - a)))
            return t * t * (3 - 2 * t)
        }
        return fraction - 0.033 * ease(0.92, 0.976) * (1 - ease(0.99, 1))
    }
}
