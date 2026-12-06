import AuthenticationServices
import CryptoKit
import Foundation

enum SupabaseConfiguration {
    private static let placeholderURLString = "https://your-project.supabase.co"

    static var projectURL: URL {
        let raw = UserDefaults.standard.string(forKey: "TodayFocus.Supabase.ProjectURL")
            ?? ProcessInfo.processInfo.environment["TODAYFOCUS_SUPABASE_URL"]
            ?? (Bundle.main.object(forInfoDictionaryKey: "TODAYFOCUS_SUPABASE_URL") as? String)
            ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, let url = URL(string: trimmed) {
            return url
        }
        return URL(string: placeholderURLString)!
    }

    static var anonKey: String {
        let raw = UserDefaults.standard.string(forKey: "TodayFocus.Supabase.AnonKey")
            ?? ProcessInfo.processInfo.environment["TODAYFOCUS_SUPABASE_ANON_KEY"]
            ?? (Bundle.main.object(forInfoDictionaryKey: "TODAYFOCUS_SUPABASE_ANON_KEY") as? String)
            ?? ""
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static var isConfigured: Bool {
        !anonKey.isEmpty && projectURL.absoluteString != placeholderURLString
    }
}

@MainActor
protocol AccountServicing: AnyObject, Sendable {
    var currentIdentity: AccountIdentity? { get }
    func restoreSession() async throws -> AccountIdentity?
    func signIn(email: String, password: String) async throws -> AccountIdentity
    func signUp(email: String, password: String, displayName: String) async throws -> AccountIdentity
    func signInWithApple() async throws -> AccountIdentity
    func signIn() async throws -> AccountIdentity
    func signOut()
}

@MainActor
final class AccountService: AccountServicing {
    private static let userIDKey = "AccountService.userID"
    private static let displayNameKey = "AccountService.displayName"
    private static let emailKey = "AccountService.email"
    private static let accessTokenKey = "AccountService.accessToken"
    private static let refreshTokenKey = "AccountService.refreshToken"

    private(set) var currentIdentity: AccountIdentity?

    init() {
        currentIdentity = loadFromDefaults()
    }

    func restoreSession() async throws -> AccountIdentity? {
        guard let identity = loadFromDefaults() else {
            currentIdentity = nil
            return nil
        }

        if let accessToken = UserDefaults.standard.string(forKey: Self.accessTokenKey) {
            let isValid = await verifySupabaseToken(accessToken)
            if !isValid {
                if let refreshToken = UserDefaults.standard.string(forKey: Self.refreshTokenKey) {
                    if let refreshedIdentity = try? await refreshSupabaseSession(refreshToken: refreshToken) {
                        currentIdentity = refreshedIdentity
                        return refreshedIdentity
                    }
                }
            }
        }

        currentIdentity = identity
        return identity
    }

    func signIn(email: String, password: String) async throws -> AccountIdentity {
        guard SupabaseConfiguration.isConfigured else {
            throw AccountServiceError.custom("尚未配置 Supabase 服务地址与 Anon Key，请在本地配置后重试。")
        }
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            throw AccountServiceError.custom("请输入邮箱和密码。")
        }

        let url = SupabaseConfiguration.projectURL.appendingPathComponent("auth/v1/token")
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "grant_type", value: "password")]
        guard let requestURL = components?.url else {
            throw AccountServiceError.custom("无效的请求地址。")
        }

        var request = URLRequest(url: requestURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(SupabaseConfiguration.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(SupabaseConfiguration.anonKey)", forHTTPHeaderField: "Authorization")

        let payload: [String: Any] = [
            "email": trimmedEmail,
            "password": password
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AccountServiceError.custom("网络请求失败，请检查网络连接。")
        }

        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]

        if httpResponse.statusCode >= 400 {
            let errorCode = json["error_code"] as? String ?? json["code"] as? String ?? ""
            let msg = json["msg"] as? String ?? json["error_description"] as? String ?? json["message"] as? String ?? ""
            throw parseSupabaseError(code: errorCode, message: msg)
        }

        guard
            let accessToken = json["access_token"] as? String,
            let user = json["user"] as? [String: Any],
            let userID = user["id"] as? String
        else {
            throw AccountServiceError.custom("登录响应解析失败。")
        }

        let refreshToken = json["refresh_token"] as? String
        let userMetadata = user["user_metadata"] as? [String: Any]
        let rawDisplayName = userMetadata?["display_name"] as? String ?? userMetadata?["full_name"] as? String
        let displayName = (rawDisplayName?.isEmpty == false) ? rawDisplayName! : (trimmedEmail.components(separatedBy: "@").first ?? "User")

        let identity = AccountIdentity(userID: userID, displayName: displayName, email: trimmedEmail)
        persistSupabaseSession(identity: identity, accessToken: accessToken, refreshToken: refreshToken)
        self.currentIdentity = identity
        return identity
    }

    func signUp(email: String, password: String, displayName: String) async throws -> AccountIdentity {
        guard SupabaseConfiguration.isConfigured else {
            throw AccountServiceError.custom("尚未配置 Supabase 服务地址与 Anon Key，请在本地配置后重试。")
        }
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            throw AccountServiceError.custom("请输入邮箱和密码。")
        }
        guard password.count >= 6 else {
            throw AccountServiceError.custom("密码长度至少需要 6 个字符。")
        }

        let finalDisplayName = trimmedName.isEmpty ? (trimmedEmail.components(separatedBy: "@").first ?? "User") : trimmedName

        let url = SupabaseConfiguration.projectURL.appendingPathComponent("auth/v1/signup")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(SupabaseConfiguration.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(SupabaseConfiguration.anonKey)", forHTTPHeaderField: "Authorization")

        let payload: [String: Any] = [
            "email": trimmedEmail,
            "password": password,
            "data": [
                "display_name": finalDisplayName
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AccountServiceError.custom("网络请求失败，请检查网络连接。")
        }

        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]

        if httpResponse.statusCode >= 400 {
            let errorCode = json["error_code"] as? String ?? json["code"] as? String ?? ""
            let msg = json["msg"] as? String ?? json["error_description"] as? String ?? json["message"] as? String ?? ""
            throw parseSupabaseError(code: errorCode, message: msg)
        }

        let userID = json["id"] as? String ?? (json["user"] as? [String: Any])?["id"] as? String
        guard let resolvedUserID = userID else {
            throw AccountServiceError.custom("注册响应解析失败。")
        }

        let accessToken = json["access_token"] as? String
        let refreshToken = json["refresh_token"] as? String
        let identity = AccountIdentity(userID: resolvedUserID, displayName: finalDisplayName, email: trimmedEmail)

        if let accessToken {
            persistSupabaseSession(identity: identity, accessToken: accessToken, refreshToken: refreshToken)
        } else {
            persistIdentity(identity)
        }
        self.currentIdentity = identity
        return identity
    }

    func signInWithApple() async throws -> AccountIdentity {
        return try await withCheckedThrowingContinuation { continuation in
            let provider = ASAuthorizationAppleIDProvider()
            let request = provider.createRequest()
            request.requestedScopes = [.fullName, .email]

            let nonce = UUID().uuidString
            let controller = ASAuthorizationController(authorizationRequests: [request])
            let delegate = AppleSignInDelegate(nonce: nonce, continuation: continuation) { [weak self] identity in
                self?.persistIdentity(identity)
                self?.currentIdentity = identity
            }
            controller.delegate = delegate
            controller.performRequests()
            objc_setAssociatedObject(controller, "delegate", delegate, .OBJC_ASSOCIATION_RETAIN)
        }
    }

    func signIn() async throws -> AccountIdentity {
        return try await signInWithApple()
    }

    func signOut() {
        if SupabaseConfiguration.isConfigured,
           let accessToken = UserDefaults.standard.string(forKey: Self.accessTokenKey) {
            Task {
                let url = SupabaseConfiguration.projectURL.appendingPathComponent("auth/v1/logout")
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.setValue(SupabaseConfiguration.anonKey, forHTTPHeaderField: "apikey")
                request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
                _ = try? await URLSession.shared.data(for: request)
            }
        }

        currentIdentity = nil
        UserDefaults.standard.removeObject(forKey: Self.userIDKey)
        UserDefaults.standard.removeObject(forKey: Self.displayNameKey)
        UserDefaults.standard.removeObject(forKey: Self.emailKey)
        UserDefaults.standard.removeObject(forKey: Self.accessTokenKey)
        UserDefaults.standard.removeObject(forKey: Self.refreshTokenKey)
    }

    private func verifySupabaseToken(_ token: String) async -> Bool {
        guard SupabaseConfiguration.isConfigured else { return false }
        let url = SupabaseConfiguration.projectURL.appendingPathComponent("auth/v1/user")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(SupabaseConfiguration.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            return false
        }
        return true
    }

    private func refreshSupabaseSession(refreshToken: String) async throws -> AccountIdentity {
        guard SupabaseConfiguration.isConfigured else {
            throw AccountServiceError.custom("尚未配置 Supabase 服务地址。")
        }
        let url = SupabaseConfiguration.projectURL.appendingPathComponent("auth/v1/token")
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token")]
        guard let requestURL = components?.url else {
            throw AccountServiceError.custom("无效请求地址。")
        }

        var request = URLRequest(url: requestURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(SupabaseConfiguration.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(SupabaseConfiguration.anonKey)", forHTTPHeaderField: "Authorization")

        let payload = ["refresh_token": refreshToken]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let newAccessToken = json["access_token"] as? String,
              let user = json["user"] as? [String: Any],
              let userID = user["id"] as? String else {
            throw AccountServiceError.custom("刷新会话失败。")
        }

        let newRefreshToken = json["refresh_token"] as? String
        let email = user["email"] as? String
        let userMetadata = user["user_metadata"] as? [String: Any]
        let displayName = userMetadata?["display_name"] as? String ?? (email?.components(separatedBy: "@").first ?? "User")

        let identity = AccountIdentity(userID: userID, displayName: displayName, email: email)
        persistSupabaseSession(identity: identity, accessToken: newAccessToken, refreshToken: newRefreshToken)
        return identity
    }

    private func parseSupabaseError(code: String, message: String) -> AccountServiceError {
        let lowerMsg = message.lowercased()
        if code == "email_not_confirmed" || lowerMsg.contains("email not confirmed") {
            return .custom("邮箱尚未通过验证，请检查收件箱确认后再登录。")
        }
        if code == "invalid_credentials" || lowerMsg.contains("invalid login credentials") {
            return .custom("邮箱或密码错误，请重试。")
        }
        if code == "user_already_exists" || lowerMsg.contains("already registered") {
            return .custom("该邮箱已被注册，请直接切换到登录。")
        }
        if code == "email_address_invalid" || (lowerMsg.contains("invalid") && lowerMsg.contains("email")) {
            return .custom("请输入有效的邮箱格式。")
        }
        if lowerMsg.contains("password") && (lowerMsg.contains("least") || lowerMsg.contains("short")) {
            return .custom("密码长度至少需要 6 个字符。")
        }
        if !message.isEmpty {
            return .custom(message)
        }
        return .custom("操作失败，请稍后重试。")
    }

    private func loadFromDefaults() -> AccountIdentity? {
        guard
            let userID = UserDefaults.standard.string(forKey: Self.userIDKey),
            let displayName = UserDefaults.standard.string(forKey: Self.displayNameKey)
        else { return nil }
        let email = UserDefaults.standard.string(forKey: Self.emailKey)
        return AccountIdentity(userID: userID, displayName: displayName, email: email)
    }

    private func persistIdentity(_ identity: AccountIdentity) {
        UserDefaults.standard.set(identity.userID, forKey: Self.userIDKey)
        UserDefaults.standard.set(identity.displayName, forKey: Self.displayNameKey)
        if let email = identity.email {
            UserDefaults.standard.set(email, forKey: Self.emailKey)
        }
    }

    private func persistSupabaseSession(identity: AccountIdentity, accessToken: String, refreshToken: String?) {
        persistIdentity(identity)
        UserDefaults.standard.set(accessToken, forKey: Self.accessTokenKey)
        if let refreshToken {
            UserDefaults.standard.set(refreshToken, forKey: Self.refreshTokenKey)
        }
    }
}

private final class AppleSignInDelegate: NSObject, ASAuthorizationControllerDelegate, @unchecked Sendable {
    private let nonce: String
    private let continuation: CheckedContinuation<AccountIdentity, Error>
    private let onSuccess: (AccountIdentity) -> Void

    init(
        nonce: String,
        continuation: CheckedContinuation<AccountIdentity, Error>,
        onSuccess: @escaping (AccountIdentity) -> Void
    ) {
        self.nonce = nonce
        self.continuation = continuation
        self.onSuccess = onSuccess
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            continuation.resume(throwing: AccountServiceError.invalidCredential)
            return
        }
        let rawUserID = credential.user
        let hashedUserID = SHA256.hash(data: Data(rawUserID.utf8))
            .compactMap { String(format: "%02x", $0) }.joined()

        let displayName: String
        if let fullName = credential.fullName {
            let parts = [fullName.givenName, fullName.familyName].compactMap { $0 }
            displayName = parts.joined(separator: " ")
        } else {
            displayName = "User"
        }

        let identity = AccountIdentity(
            userID: hashedUserID,
            displayName: displayName.isEmpty ? "User" : displayName,
            email: credential.email
        )
        onSuccess(identity)
        continuation.resume(returning: identity)
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        continuation.resume(throwing: error)
    }
}

enum AccountServiceError: Error, LocalizedError, Equatable {
    case invalidCredential
    case notAvailable
    case custom(String)

    var errorDescription: String? {
        switch self {
        case .invalidCredential: return "Apple ID 凭证无效。"
        case .notAvailable: return "Apple 登录当前不可用。"
        case .custom(let message): return message
        }
    }
}

@MainActor
final class StubAccountService: AccountServicing {
    var stubbedIdentity: AccountIdentity?

    var currentIdentity: AccountIdentity? { stubbedIdentity }

    func restoreSession() async throws -> AccountIdentity? {
        return stubbedIdentity
    }

    func signIn(email: String, password: String) async throws -> AccountIdentity {
        if let identity = stubbedIdentity {
            return identity
        }
        let identity = AccountIdentity(userID: "mock-\(email)", displayName: email.components(separatedBy: "@").first ?? "User", email: email)
        stubbedIdentity = identity
        return identity
    }

    func signUp(email: String, password: String, displayName: String) async throws -> AccountIdentity {
        let name = displayName.isEmpty ? "User" : displayName
        let identity = AccountIdentity(userID: "mock-\(email)", displayName: name, email: email)
        stubbedIdentity = identity
        return identity
    }

    func signInWithApple() async throws -> AccountIdentity {
        guard let identity = stubbedIdentity else {
            throw AccountServiceError.notAvailable
        }
        return identity
    }

    func signIn() async throws -> AccountIdentity {
        return try await signInWithApple()
    }

    func signOut() {
        stubbedIdentity = nil
    }
}

