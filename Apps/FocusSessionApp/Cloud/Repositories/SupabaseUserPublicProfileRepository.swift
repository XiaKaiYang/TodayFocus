import Foundation

final class SupabaseUserPublicProfileRepository: UserPublicProfileRepositoryProtocol, @unchecked Sendable {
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
        request.timeoutInterval = 3.0
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }

    func fetch(userID: String) async throws -> UserPublicProfileRecord? {
        guard let request = makeRequest(
            path: "user_profiles",
            queryItems: [
                URLQueryItem(name: "user_id", value: "eq.\(userID)"),
                URLQueryItem(name: "select", value: "*"),
                URLQueryItem(name: "limit", value: "1")
            ]
        ) else { return nil }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
                return nil
            }

            let jsonArray = (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
            guard let first = jsonArray.first else { return nil }

            return parseProfile(first)
        } catch {
            return nil
        }
    }

    func upsert(_ record: UserPublicProfileRecord) async throws {
        guard var request = makeRequest(path: "user_profiles", method: "POST") else { return }
        request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")

        var payload: [String: Any] = [
            "user_id": record.userID,
            "display_name": record.displayName,
            "bio": record.bio,
            "avatar": record.avatar,
            "total_verified_minutes": record.totalVerifiedMinutes,
            "total_wins": record.totalWins,
            "total_penalty_count": record.totalPenaltyCount,
            "updated_at": isoFormatter.string(from: Date())
        ]

        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        do {
            _ = try await URLSession.shared.data(for: request)
        } catch {
            print("[SupabaseUserPublicProfileRepository] Upsert error: \(error)")
        }
    }

    private func parseProfile(_ json: [String: Any]) -> UserPublicProfileRecord? {
        guard
            let userID = json["user_id"] as? String,
            let displayName = json["display_name"] as? String
        else { return nil }

        let avatar = json["avatar"] as? String ?? "avatar:cat"
        var record = UserPublicProfileRecord(
            userID: userID,
            displayName: displayName,
            bio: json["bio"] as? String ?? "",
            avatar: avatar
        )
        record.totalVerifiedMinutes = json["total_verified_minutes"] as? Int ?? 0
        record.totalWins = json["total_wins"] as? Int ?? 0
        record.totalPenaltyCount = json["total_penalty_count"] as? Int ?? 0
        return record
    }
}
