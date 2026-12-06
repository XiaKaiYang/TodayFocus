import Foundation

@MainActor
final class SupabaseTaskSyncService: ObservableObject, Sendable {
    private let baseURL: URL
    private let anonKey: String
    private let isoFormatter: ISO8601DateFormatter

    init(
        baseURL: URL = SupabaseConfiguration.projectURL,
        anonKey: String = SupabaseConfiguration.anonKey
    ) {
        self.baseURL = baseURL
        self.anonKey = anonKey
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.isoFormatter = formatter
    }

    private func makeRequest(path: String, queryItems: [URLQueryItem] = [], method: String = "GET") -> URLRequest? {
        guard !anonKey.isEmpty, baseURL.host != "your-project.supabase.co" else { return nil }
        let endpoint = baseURL.appendingPathComponent("rest/v1/\(path)")
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        if !queryItems.isEmpty {
            components?.queryItems = queryItems
        }
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }

    func syncTask(_ task: FocusTask, for userID: String) async {
        guard var request = makeRequest(path: "tasks", method: "POST") else { return }
        request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")

        let subtasksData = (try? JSONEncoder().encode(task.subtasks)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        let subtasksJson = (try? JSONSerialization.jsonObject(with: Data(subtasksData.utf8))) ?? []

        var payload: [String: Any] = [
            "id": task.id.uuidString,
            "user_id": userID,
            "title": task.title,
            "estimated_minutes": task.estimatedMinutes,
            "priority": task.priority.rawValue,
            "is_completed": task.isCompleted,
            "display_order": task.displayOrder,
            "subtasks": subtasksJson,
            "created_at": isoFormatter.string(from: task.createdAt),
            "updated_at": isoFormatter.string(from: Date())
        ]
        if let details = task.details {
            payload["details"] = details
        }
        if let completedAt = task.completedAt {
            payload["completed_at"] = isoFormatter.string(from: completedAt)
        }

        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        _ = try? await URLSession.shared.data(for: request)
    }

    func fetchRemoteTasks(for userID: String) async -> [FocusTask] {
        guard let request = makeRequest(
            path: "tasks",
            queryItems: [
                URLQueryItem(name: "user_id", value: "eq.\(userID)"),
                URLQueryItem(name: "select", value: "*"),
                URLQueryItem(name: "order", value: "created_at.desc")
            ]
        ) else { return [] }

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            return []
        }

        let jsonArray = (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
        return jsonArray.compactMap(parseTask)
    }

    private func parseTask(_ json: [String: Any]) -> FocusTask? {
        guard
            let idString = json["id"] as? String,
            let id = UUID(uuidString: idString),
            let title = json["title"] as? String
        else { return nil }

        let details = json["details"] as? String
        let estimatedMinutes = json["estimated_minutes"] as? Int ?? 25
        let priorityRaw = json["priority"] as? String ?? "none"
        let priority = TaskPriority(rawValue: priorityRaw) ?? .none
        let isCompleted = json["is_completed"] as? Bool ?? false
        let createdAt = (json["created_at"] as? String).flatMap(parseDate) ?? Date()
        let completedAt = (json["completed_at"] as? String).flatMap(parseDate)
        let displayOrder = json["display_order"] as? Int ?? 0

        var subtasks: [TaskSubtask] = []
        if let subtasksJson = json["subtasks"] {
            if let subtasksData = try? JSONSerialization.data(withJSONObject: subtasksJson),
               let decoded = try? JSONDecoder().decode([TaskSubtask].self, from: subtasksData) {
                subtasks = decoded
            }
        }

        return FocusTask(
            id: id,
            title: title,
            details: details,
            estimatedMinutes: estimatedMinutes,
            priority: priority,
            subtasks: subtasks,
            isCompleted: isCompleted,
            createdAt: createdAt,
            completedAt: completedAt,
            displayOrder: displayOrder
        )
    }

    private func parseDate(_ string: String) -> Date? {
        if let date = isoFormatter.date(from: string) { return date }
        let fallback = ISO8601DateFormatter()
        return fallback.date(from: string)
    }
}
