import Foundation

struct AccountIdentity: Equatable, Sendable {
    let userID: String
    let displayName: String
    let email: String?
    let avatar: String?

    init(userID: String, displayName: String, email: String? = nil, avatar: String? = "avatar:cat") {
        self.userID = userID
        self.displayName = displayName
        self.email = email
        self.avatar = avatar
    }
}
