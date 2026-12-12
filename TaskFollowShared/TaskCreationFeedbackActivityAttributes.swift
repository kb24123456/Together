import ActivityKit

nonisolated struct TaskCreationFeedbackActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        let confirmed: Bool?

        // Older feedback activities omitted this field and showed the final confirmation.
        var showsCheckmark: Bool { confirmed != false }
    }
}
