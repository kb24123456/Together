import AppIntents

struct CreateTodoIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "创建待办"
    static let description = IntentDescription("在一二的今天列表添加一条待办。")
    static let supportedModes: IntentModes = .background
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @available(iOS 27.0, *)
    static let allowedExecutionTargets: IntentExecutionTargets = .main

    @Parameter(title: "标题") var taskTitle: String

    @Dependency private var appBootstrapper: AppBootstrapper

    static var parameterSummary: some ParameterSummary {
        Summary("创建待办 \(\.$taskTitle)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await appBootstrapper.createTaskFromShortcut(title: taskTitle)
        await TaskCreationFeedbackActivity.present()
        return .result()
    }
}
