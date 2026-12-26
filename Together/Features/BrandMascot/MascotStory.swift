import Foundation

/// A new instance belongs to one uninterrupted performance. A late drawable
/// callback can only confirm its own run, even if the same chapter starts again.
@MainActor
final class MascotStoryRun {
    let episode: MascotEpisode
    private var lastAge: Float = 0
    private var interrupted = false
    private var awaitingPresentation = false
    private(set) var presented = false

    init(_ episode: MascotEpisode) { self.episode = episode }

    /// Track continuity locally. Only the closing beat needs a display callback.
    func needsConfirmation(for moment: SIMD4<Float>) -> Bool {
        guard !interrupted, !awaitingPresentation, moment.x == Float(episode.rawValue) else { return false }
        let age = moment.y
        guard age >= lastAge, age - lastAge <= 0.38 else {
            interrupted = true
            return false
        }
        lastAge = age
        awaitingPresentation = age >= Float(episode.duration) - 0.38
        return awaitingPresentation
    }

    func confirmPresentation() {
        if awaitingPresentation { presented = true }
    }
}

/// Local dates decide when the next chapter fits. Monotonic time drives the
/// performance itself, so changing the clock cannot advance an on-screen pose.
nonisolated struct MascotStoryProgress: Codable, Equatable {
    private(set) var lastChapter: MascotEpisode?
    private(set) var lastChapterAt: Date?
    private(set) var lastGiftAt: Date?

    private func period(_ date: Date, calendar: Calendar) -> Int {
        switch calendar.component(.hour, from: date) {
        case ..<11: 0
        case ..<14: 1
        case ..<18: 2
        default: 3
        }
    }

    func chapter(at date: Date, calendar: Calendar) -> MascotEpisode? {
        guard let lastChapter, let previous = lastChapterAt else { return .rain }
        let elapsed = date.timeIntervalSince(previous)
        let changedDay = !calendar.isDate(date, inSameDayAs: previous)
        // A badly mis-set clock corrected by a day or more must not lock the story.
        if elapsed > -86_400 {
            if lastChapter == .butterfly {
                guard changedDay, elapsed >= 8 * 3600 else { return nil }
            } else {
                let changedPeriod = changedDay || period(previous, calendar: calendar) != period(date, calendar: calendar)
                guard elapsed >= 2 * 3600 || (changedPeriod && elapsed >= 20 * 60) else { return nil }
            }
        }
        switch lastChapter {
        case .rain: return .sprout
        case .sprout: return .bloom
        case .bloom: return .butterfly
        case .butterfly, .gift: return .rain
        }
    }

    func canGiveGift(at date: Date, calendar: Calendar) -> Bool {
        guard let lastGiftAt else { return true }
        return !calendar.isDate(lastGiftAt, inSameDayAs: date)
            && (date >= lastGiftAt || lastGiftAt.timeIntervalSince(date) >= 86_400)
    }

    mutating func finish(_ episode: MascotEpisode, at date: Date) {
        if episode == .gift {
            lastGiftAt = date
        } else {
            lastChapter = episode
            lastChapterAt = date
        }
    }
}

/// One local bookmark per installation. No task identifiers or contents, no
/// cloud writes. Only the home playback session owns a bookmark.
@MainActor
final class MascotStoryBook {
    private static let key = "brandMascot.story.v1"
    private let defaults: UserDefaults
    private var progress: MascotStoryProgress
    private var retryAfter: TimeInterval = 0

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        progress = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(MascotStoryProgress.self, from: $0) }
            ?? MascotStoryProgress()
    }

    func nextChapter(at date: Date, uptime: TimeInterval, calendar: Calendar = .current) -> MascotEpisode? {
        guard uptime >= retryAfter else { return nil }
        return progress.chapter(at: date, calendar: calendar)
    }

    func canGiveGift(at date: Date, calendar: Calendar = .current) -> Bool {
        progress.canGiveGift(at: date, calendar: calendar)
    }

    func began(at uptime: TimeInterval) {
        // If interrupted, let ordinary expressions take a turn before retrying.
        retryAfter = uptime + 90
    }

    func finish(_ episode: MascotEpisode, at date: Date) {
        progress.finish(episode, at: date)
        if let data = try? JSONEncoder().encode(progress) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
