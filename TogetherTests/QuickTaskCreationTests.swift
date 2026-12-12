import Foundation
import SwiftData
import Testing
import TogetherCore
@testable import Together

@MainActor
@Suite("Shortcut task creation")
struct QuickTaskCreationTests {
    @Test func savesARegularTaskForTodayInTheExistingSpace() async throws {
        let (store, service) = try makeServices()
        let identityService = PersonalIdentityService(container: store)
        try seedExistingIdentity(in: store)
        let identity = identityService.resolve(afterInitialCloudImport: false)
        guard case let .ready(storedUser, space) = identity else {
            Issue.record("Expected a persisted personal space")
            return
        }
        var user = storedUser
        user.preferences.appLockEnabled = false

        let before = Date.now
        let destination = try await QuickTaskCreation.save(
            title: " 交报表 \n", identity: .ready(user: user, space: space), using: service
        )
        let after = Date.now

        let records = try ModelContext(store).fetch(FetchDescriptor<PersistentItem>())
        #expect(records.count == 1)
        let task = try #require(records.first)
        let dueAt = try #require(task.dueAt)
        let calendar = Calendar.current
        #expect(destination.spaceID == space.id)
        #expect(destination.actorID == user.id)
        #expect(task.spaceID == space.id && task.creatorID == user.id)
        #expect(task.title == "交报表")
        #expect(dueAt == calendar.startOfDay(for: before) || dueAt == calendar.startOfDay(for: after))
        #expect(task.statusRawValue == ItemStatus.inProgress.rawValue && !task.isDraft)
        #expect(!task.hasExplicitTime && task.remindAt == nil && task.repeatRuleData == nil)
    }

    @Test func rejectsUnconfirmedIdentityBlankTitleAndAppLock() async throws {
        let (store, service) = try makeServices()
        let identityService = PersonalIdentityService(container: store)
        let missingIdentity = identityService.resolve(afterInitialCloudImport: false)

        await #expect(throws: QuickTaskCreationError.identityUnavailable) {
            try await QuickTaskCreation.save(title: "交报表", identity: missingIdentity, using: service)
        }
        await #expect(throws: QuickTaskCreationError.emptyTitle) {
            try await QuickTaskCreation.save(title: " \n\t", identity: missingIdentity, using: service)
        }
        let context = ModelContext(store)
        #expect(try context.fetchCount(FetchDescriptor<PersistentSpace>()) == 0)

        try seedExistingIdentity(in: store)
        guard case let .ready(user, space) = identityService.resolve(afterInitialCloudImport: false) else {
            Issue.record("Expected a persisted personal space")
            return
        }
        var lockedUser = user
        lockedUser.preferences.appLockEnabled = true
        await #expect(throws: QuickTaskCreationError.appLocked) {
            try await QuickTaskCreation.save(title: "交报表", identity: .ready(user: lockedUser, space: space), using: service)
        }
        #expect(try context.fetchCount(FetchDescriptor<PersistentItem>()) == 0)
    }

    private func seedExistingIdentity(in store: ModelContainer) throws {
        let context = ModelContext(store)
        context.insert(PersistentUserProfile(user: MockDataFactory.makeCurrentUser()))
        context.insert(PersistentSpace(space: MockDataFactory.makeSingleSpace()))
        try context.save()
    }

    private func makeServices() throws -> (ModelContainer, DefaultTaskApplicationService) {
        let schema = Schema(versionedSchema: TogetherSchemaV5.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let store = try ModelContainer(for: schema, configurations: configuration)
        return (store, DefaultTaskApplicationService(
            itemRepository: LocalItemRepository(container: store),
            syncCoordinator: NoOpSyncCoordinator(),
            reminderScheduler: MockReminderScheduler()
        ))
    }
}
