import Foundation

enum TodayWidgetConstants {
    nonisolated static let appGroupIdentifier = TogetherBuildIdentity.appGroupIdentifier

    nonisolated static let listWidgetKind = TogetherBuildIdentity.widgetKind
    nonisolated static let snapshotFileName = "today-widget-snapshot.json"

    nonisolated static var todayDeepLink: URL {
        TogetherBuildIdentity.deepLink("today")
    }

    nonisolated static var newTaskDeepLink: URL {
        TogetherBuildIdentity.deepLink("new-task")
    }

    nonisolated static func taskDeepLink(taskID: UUID) -> URL {
        TogetherBuildIdentity.deepLink("task/\(taskID.uuidString)")
    }
}
