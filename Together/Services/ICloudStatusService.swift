import CloudKit
import Foundation

/// Checks iCloud account availability and reports status for UI gating.
enum ICloudStatus: Equatable, Sendable {
    case available
    case noAccount
    case restricted
    case couldNotDetermine
    case temporarilyUnavailable
}

enum ICloudStatusService {
    /// Checks the current iCloud account status.
    static func checkStatus(
        container: CKContainer? = nil
    ) async -> ICloudStatus {
        #if TOGETHER_DEMO
        return .noAccount
        #else
        let container = container ?? CKContainer(identifier: CloudKitSyncConfiguration.defaultContainerIdentifier)
        do {
            let status = try await container.accountStatus()
            switch status {
            case .available:
                return .available
            case .noAccount:
                return .noAccount
            case .restricted:
                return .restricted
            case .couldNotDetermine:
                return .couldNotDetermine
            case .temporarilyUnavailable:
                return .temporarilyUnavailable
            @unknown default:
                return .couldNotDetermine
            }
        } catch {
            return .couldNotDetermine
        }
        #endif
    }

    /// Returns the current user's iCloud record ID, or nil if unavailable.
    static func currentUserRecordID(
        container: CKContainer? = nil
    ) async -> CKRecord.ID? {
        #if TOGETHER_DEMO
        return nil
        #else
        let container = container ?? CKContainer(identifier: CloudKitSyncConfiguration.defaultContainerIdentifier)
        return try? await container.userRecordID()
        #endif
    }
}
