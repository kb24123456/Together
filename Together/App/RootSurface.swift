import Foundation

enum RootSurface: Hashable, CaseIterable {
    case today
    case routines
    case screenshots

    var composer: ComposerRoute {
        switch self {
        case .today, .screenshots: .newTask
        case .routines: .newPeriodicTask
        }
    }
}
