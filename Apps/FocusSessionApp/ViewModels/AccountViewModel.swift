import Foundation

enum AccountState: Equatable {
    case signedOut
    case signingIn
    case profileLoading(AccountIdentity)
    case ready(AccountIdentity, UserPublicProfileRecord)
    case error(String)
}

@MainActor
final class AccountViewModel: ObservableObject {
    @Published private(set) var state: AccountState = .signedOut

    private let accountService: any AccountServicing
    private let profileRepository: any UserPublicProfileRepositoryProtocol
    private let cloudProfileSyncAvailabilityProvider: @Sendable () -> Bool

    init(
        accountService: any AccountServicing = AccountService(),
        profileRepository: any UserPublicProfileRepositoryProtocol = SupabaseUserPublicProfileRepository(),
        cloudProfileSyncAvailabilityProvider: @escaping @Sendable () -> Bool = { true }
    ) {
        self.accountService = accountService
        self.profileRepository = profileRepository
        self.cloudProfileSyncAvailabilityProvider = cloudProfileSyncAvailabilityProvider
    }

    func restoreSession() async {
        do {
            guard let identity = try await accountService.restoreSession() else {
                state = .signedOut
                return
            }
            await loadProfile(for: identity)
        } catch {
            state = .error(error.localizedDescription)
        }
    }

    func signIn(email: String, password: String) {
        Task {
            state = .signingIn
            do {
                let identity = try await accountService.signIn(email: email, password: password)
                await loadProfile(for: identity)
            } catch {
                state = .error(error.localizedDescription)
            }
        }
    }

    func signUp(email: String, password: String, displayName: String) {
        Task {
            state = .signingIn
            do {
                let identity = try await accountService.signUp(email: email, password: password, displayName: displayName)
                await loadProfile(for: identity)
            } catch {
                state = .error(error.localizedDescription)
            }
        }
    }

    func signInWithApple() {
        Task {
            state = .signingIn
            do {
                let identity = try await accountService.signInWithApple()
                await loadProfile(for: identity)
            } catch {
                state = .error(error.localizedDescription)
            }
        }
    }

    func signIn() {
        signInWithApple()
    }

    func dismissError() {
        state = .signedOut
    }

    func signOut() {
        accountService.signOut()
        state = .signedOut
    }

    func updateBio(_ bio: String) async throws {
        guard case let .ready(identity, profile) = state else {
            throw AccountProfileUpdateError.notReady
        }

        let trimmedBio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
        var updatedProfile = profile
        updatedProfile.bio = trimmedBio

        if cloudProfileSyncAvailabilityProvider() {
            try await profileRepository.upsert(updatedProfile)
        }

        state = .ready(identity, updatedProfile)
    }

    func updateDisplayName(_ name: String) async throws {
        guard case let .ready(identity, profile) = state else {
            throw AccountProfileUpdateError.notReady
        }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        var updatedProfile = profile
        updatedProfile.displayName = trimmedName

        if cloudProfileSyncAvailabilityProvider() {
            try await profileRepository.upsert(updatedProfile)
        }

        let updatedIdentity = AccountIdentity(
            userID: identity.userID,
            displayName: trimmedName,
            email: identity.email,
            avatar: identity.avatar
        )
        state = .ready(updatedIdentity, updatedProfile)
    }

    func updateAvatar(_ avatar: String) async throws {
        guard case let .ready(identity, profile) = state else {
            throw AccountProfileUpdateError.notReady
        }

        var updatedProfile = profile
        updatedProfile.avatar = avatar

        if cloudProfileSyncAvailabilityProvider() {
            try await profileRepository.upsert(updatedProfile)
        }

        let updatedIdentity = AccountIdentity(
            userID: identity.userID,
            displayName: identity.displayName,
            email: identity.email,
            avatar: avatar
        )
        state = .ready(updatedIdentity, updatedProfile)
    }

    var currentUserID: String? {
        switch state {
        case .ready(let identity, _):
            return identity.userID
        case .profileLoading(let identity):
            return identity.userID
        default:
            return accountService.currentIdentity?.userID
        }
    }

    var isSignedIn: Bool {
        switch state {
        case .ready, .profileLoading:
            return true
        case .signedOut, .signingIn, .error:
            return false
        }
    }

    var displayName: String? {
        switch state {
        case .ready(let identity, _):
            return identity.displayName
        case .profileLoading(let identity):
            return identity.displayName
        default:
            return nil
        }
    }

    var currentProfile: UserPublicProfileRecord? {
        if case .ready(_, let profile) = state {
            return profile
        }
        return nil
    }

    private func loadProfile(for identity: AccountIdentity) async {
        guard cloudProfileSyncAvailabilityProvider() else {
            state = .ready(
                identity,
                UserPublicProfileRecord(userID: identity.userID, displayName: identity.displayName)
            )
            return
        }

        state = .profileLoading(identity)
        do {
            if let existing = try await profileRepository.fetch(userID: identity.userID) {
                state = .ready(identity, existing)
            } else {
                let newProfile = UserPublicProfileRecord(userID: identity.userID, displayName: identity.displayName)
                try await profileRepository.upsert(newProfile)
                state = .ready(identity, newProfile)
            }
        } catch {
            state = .error(error.localizedDescription)
        }
    }
}

enum AccountProfileUpdateError: LocalizedError {
    case notReady

    var errorDescription: String? {
        switch self {
        case .notReady:
            return "账户资料尚未准备好。"
        }
    }
}
