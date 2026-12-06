import Foundation

public struct FocusTimeSegment: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var startedAt: Date
    public var endedAt: Date

    public var durationSeconds: Int {
        max(0, Int(endedAt.timeIntervalSince(startedAt)))
    }

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        endedAt: Date
    ) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
    }
}
