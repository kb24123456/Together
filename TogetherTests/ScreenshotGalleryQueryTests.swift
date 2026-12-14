import Foundation
import SwiftData
import Testing
import TogetherCore
@testable import Together

@MainActor
struct ScreenshotGalleryQueryTests {
    @Test func galleryIncludesHistoryButNotForeignDeletedOrUnattachedTasks() throws {
        let schema = Schema([PersistentItem.self, PersistentTaskScreenshot.self])
        let store = try ModelContainer(for: schema, configurations: ModelConfiguration(
            schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(store)
        let space = UUID()
        let now = Date.now

        func makeTask(in space: UUID, age: TimeInterval, archived: Bool = false, deleted: Bool = false) -> UUID {
            let id = UUID(), created = now.addingTimeInterval(-age)
            let item = PersistentItem(id: id, spaceID: space, listID: nil, projectID: nil, creatorID: UUID(),
                                      title: "取件", notes: nil, locationText: nil, dueAt: now,
                                      hasExplicitTime: false, remindAt: nil,
                                      statusRawValue: archived ? "completed" : "inProgress",
                                      lastActionByUserID: nil, lastActionAt: nil, createdAt: created, updatedAt: now,
                                      completedAt: archived ? created : nil, isPinned: false, isDraft: false,
                                      isArchived: archived, archivedAt: archived ? now : nil, repeatRuleData: nil,
                                      isLocallyDeleted: deleted)
            context.insert(item)
            return id
        }
        let old = makeTask(in: space, age: 920_000, archived: true)
        let new = makeTask(in: space, age: 5)
        let deleted = makeTask(in: space, age: 10, deleted: true)
        let foreign = makeTask(in: UUID(), age: 2)
        _ = makeTask(in: space, age: 1)
        try context.save()
        let query = PersistentTaskScreenshot.tasks(in: space, ids: [old, new, deleted, foreign, new, UUID()])
        let result = try context.fetch(query)
        #expect(result.map(\.id) == [new, old])
        result.first?.dueAt = now.addingTimeInterval(-2_000_000)
        try context.save()
        #expect(try context.fetch(query).map(\.id) == [new, old])
    }
}
