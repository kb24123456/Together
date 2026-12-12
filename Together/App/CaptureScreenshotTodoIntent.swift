import AppIntents
import UniformTypeIdentifiers

struct CaptureScreenshotTodoIntent: AppIntent {
    static let title: LocalizedStringResource = "截屏记待办"
    static let description = IntentDescription("接收“截屏”动作的图片，在一二中裁切并确认添加到今天。")
    static let supportedModes: IntentModes = .foreground(.immediate)
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @available(iOS 27.0, *)
    static let allowedExecutionTargets: IntentExecutionTargets = .main

    @Parameter(title: "截图", supportedContentTypes: [.image]) var screenshot: IntentFile

    @Dependency private var appBootstrapper: AppBootstrapper

    static var parameterSummary: some ParameterSummary {
        Summary("用 \(\.$screenshot) 记待办")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let capture = try await ScreenshotCapture.read(screenshot)
        try Task.checkCancellation()
        try appBootstrapper.presentScreenshotCapture(capture)
        return .result()
    }
}
