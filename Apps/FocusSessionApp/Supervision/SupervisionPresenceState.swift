import Foundation

enum SeatState: String, Codable, Sendable {
    case present, away, unknown
}

enum ActivityState: String, Codable, Sendable {
    case active, inactive, unknown
}
