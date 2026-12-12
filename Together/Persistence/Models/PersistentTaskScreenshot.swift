import Foundation
import SwiftData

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
