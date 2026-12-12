import Foundation

nonisolated enum QuickTaskCreationError: LocalizedError, CustomLocalizedStringResourceConvertible {
    case emptyTitle
    case identityUnavailable
    case appLocked
    case saveFailed

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .emptyTitle: "请输入待办标题。"
        case .identityUnavailable: "个人空间尚未就绪。请打开一二后重试。"
        case .appLocked: "一二已启用应用锁。请在一二内创建待办。"
        case .saveFailed: "暂时无法保存待办。请打开一二检查后重试。"
        }
    }

    var errorDescription: String? { String(localized: localizedStringResource) }
}

@MainActor
enum QuickTaskCreation {
    static func save(
        title: String,
        identity: PersonalIdentityResolution,
        using taskService: TaskApplicationServiceProtocol
    ) async throws -> (spaceID: UUID, actorID: UUID) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw QuickTaskCreationError.emptyTitle }
        guard case let .ready(user, space) = identity else { throw QuickTaskCreationError.identityUnavailable }
        guard !user.preferences.appLockEnabled else { throw QuickTaskCreationError.appLocked }

        do {
            _ = try await taskService.createTask(in: space.id, actorID: user.id, draft: TaskDraft(title: title))
        } catch {
            throw QuickTaskCreationError.saveFailed
        }
        return (space.id, user.id)
    }
}
