import Foundation

enum AppDeepLink: Equatable, Sendable {
    case today
    case newTask
    case task(UUID)

    init?(url: URL) {
        guard url.scheme?.lowercased() == TogetherBuildIdentity.urlScheme else { return nil }
        let host = url.host?.lowercased()
        let pathComponents = url.pathComponents.filter { $0 != "/" }

        if host == "today", pathComponents.isEmpty {
            self = .today
        } else if host == "new-task", pathComponents.isEmpty {
            self = .newTask
        } else if host == "task",
                  pathComponents.count == 1,
                  let id = UUID(uuidString: pathComponents[0]) {
            self = .task(id)
        } else {
            return nil
        }
    }

    var url: URL {
        switch self {
        case .today:
            return TogetherBuildIdentity.deepLink("today")
        case .newTask:
            return TogetherBuildIdentity.deepLink("new-task")
        case .task(let id):
            return TogetherBuildIdentity.deepLink("task/\(id.uuidString)")
        }
    }
}
