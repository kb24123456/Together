import AppIntents
import Foundation

struct QuickCaptureTodoIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "一二快速记"
    static let description = IntentDescription("请求输入标题，并在今天添加一条待办。")
    static let supportedModes: IntentModes = .background
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @available(iOS 27.0, *)
    static let allowedExecutionTargets: IntentExecutionTargets = .main

    @Parameter(title: "标题") var taskTitle: String?

    @Dependency private var appBootstrapper: AppBootstrapper

    static var parameterSummary: some ParameterSummary {
        Summary("一二快速记") {
            \.$taskTitle
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let activityID = await TaskCreationFeedbackActivity.begin()
        try await withTaskCancellationHandler {
            do {
                try Task.checkCancellation()
                let title: String
                if let taskTitle, !taskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    title = taskTitle
                } else {
                    title = try await $taskTitle.requestValue("待办标题")
                }
                try Task.checkCancellation()
                try await appBootstrapper.createTaskFromShortcut(title: title)
                await TaskCreationFeedbackActivity.confirm(activityID)
            } catch {
                await TaskCreationFeedbackActivity.end(activityID)
                throw error
            }
        } onCancel: {
            Task { await TaskCreationFeedbackActivity.end(activityID) }
        }
        return .result()
    }
}
