import Foundation
import SwiftData
import TogetherCore

@Model
final class PersistentTaskScreenshot {
    #Index<PersistentTaskScreenshot>([\.taskID])
    var taskID: UUID = UUID()
    var thumbnail: Data?
    @Attribute(.externalStorage) var image: Data?

    init(taskID: UUID, attachment: ScreenshotImage) {
        self.taskID = taskID
        thumbnail = attachment.thumbnail
        image = attachment.image
    }
}

extension PersistentTaskScreenshot {
    static func tasks(in space: UUID, ids: [UUID]) -> FetchDescriptor<PersistentItem> {
        FetchDescriptor(predicate: #Predicate<PersistentItem> {
            $0.spaceID == space && !$0.isLocallyDeleted && ids.contains($0.id)
        }, sortBy: [SortDescriptor(\PersistentItem.createdAt, order: .reverse), SortDescriptor(\PersistentItem.id)])
    }
}
