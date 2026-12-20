import Foundation

enum ComposerRoute: String, Identifiable {
    case newTask
    case newPeriodicTask

    var id: String { rawValue }
}

enum ProfileRoute: Hashable {
    case completedHistory
    case dataManagement
    case accountDeletion
    case reminderTest
    case quickActionsGuide
    case about
}
