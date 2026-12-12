import ActivityKit
import Foundation
import os

@MainActor
enum TaskCreationFeedbackActivity {
    private typealias FeedbackActivity = Activity<TaskCreationFeedbackActivityAttributes>

    private static let logger = Logger(subsystem: "com.pigdog.Together", category: "TaskCreationFeedback")
    private static var activeActivity: FeedbackActivity?

    static func begin() async -> String? {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, !Task.isCancelled else { return nil }
        guard activeActivity?.activityState != .active else { return nil }
        await dismissOrphanedActivities()
        guard activeActivity?.activityState != .active, !Task.isCancelled else { return nil }

        do {
            let activity = try FeedbackActivity.request(
                attributes: TaskCreationFeedbackActivityAttributes(),
                content: ActivityContent(state: .init(confirmed: false), staleDate: nil),
                pushType: nil
            )
            activeActivity = activity
            return activity.id
        } catch {
            logger.info("Creation activity unavailable: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    static func present() async {
        guard let activityID = await begin() else { return }
        try? await Task.sleep(for: .milliseconds(220))
        await confirm(activityID)
    }

    static func dismissOrphanedActivities() async {
        for activity in FeedbackActivity.activities
        where activity.id != activeActivity?.id || activity.activityState != .active {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    static func confirm(_ activityID: String?) async {
        guard let activeActivity, activeActivity.id == activityID else { return }
        if !Task.isCancelled {
            await activeActivity.update(ActivityContent(state: .init(confirmed: true), staleDate: .now.addingTimeInterval(4)))
            try? await Task.sleep(for: .milliseconds(1150))
        }
        await end(activityID)
    }

    static func end(_ activityID: String?) async {
        guard let activity = activeActivity, activity.id == activityID else { return }
        activeActivity = nil
        await activity.end(nil, dismissalPolicy: .immediate)
    }
}
