import Foundation
import SwiftUI

enum BadgeCategory: String, CaseIterable, Sendable {
    case focus = "专注成就"
    case milestone = "长期里程碑"
    case habit = "自律习惯"
}

struct AchievementBadge: Identifiable, Sendable {
    let id: String
    let title: String
    let description: String
    let icon: String
    let category: BadgeCategory
    let requiredMinutes: Int
    let requiredWins: Int
    let isHabitBadge: Bool

    init(
        id: String,
        title: String,
        description: String,
        icon: String,
        category: BadgeCategory,
        requiredMinutes: Int = 0,
        requiredWins: Int = 0,
        isHabitBadge: Bool = false
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.icon = icon
        self.category = category
        self.requiredMinutes = requiredMinutes
        self.requiredWins = requiredWins
        self.isHabitBadge = isHabitBadge
    }

    func isUnlocked(profile: UserPublicProfileRecord) -> Bool {
        if requiredMinutes > 0 && profile.totalVerifiedMinutes >= requiredMinutes {
            return true
        }
        if requiredWins > 0 && profile.totalWins >= requiredWins {
            return true
        }
        if isHabitBadge && profile.totalVerifiedMinutes >= 25 && profile.totalPenaltyCount == 0 {
            return true
        }
        return false
    }

    func progressText(profile: UserPublicProfileRecord) -> String {
        if isUnlocked(profile: profile) {
            return "已解锁"
        }
        if requiredMinutes > 0 {
            let current = min(profile.totalVerifiedMinutes, requiredMinutes)
            return "\(current)/\(requiredMinutes) 分钟"
        }
        if requiredWins > 0 {
            let current = min(profile.totalWins, requiredWins)
            return "\(current)/\(requiredWins) 胜"
        }
        if isHabitBadge {
            return profile.totalPenaltyCount > 0 ? "需 0 违规" : "完成 1 次无违规专注"
        }
        return "未达成"
    }

    static let allBadges: [AchievementBadge] = [
        AchievementBadge(
            id: "badge_first_focus",
            title: "初露锋芒",
            description: "完成第 1 次有效专注",
            icon: "🌱",
            category: .focus,
            requiredMinutes: 1
        ),
        AchievementBadge(
            id: "badge_apprentice",
            title: "专注学徒",
            description: "累计专注达到 60 分钟",
            icon: "⏱️",
            category: .focus,
            requiredMinutes: 60
        ),
        AchievementBadge(
            id: "badge_master",
            title: "沉浸大师",
            description: "累计专注达到 300 分钟",
            icon: "🔥",
            category: .focus,
            requiredMinutes: 300
        ),
        AchievementBadge(
            id: "badge_grandmaster",
            title: "自律宗师",
            description: "累计专注达到 1000 分钟",
            icon: "👑",
            category: .focus,
            requiredMinutes: 1000
        ),
        AchievementBadge(
            id: "badge_first_win",
            title: "渐入佳境",
            description: "累计专注达到 120 分钟",
            icon: "⚔️",
            category: .milestone,
            requiredMinutes: 120
        ),
        AchievementBadge(
            id: "badge_win_streak",
            title: "持之以恒",
            description: "累计专注达到 600 分钟",
            icon: "🏆",
            category: .milestone,
            requiredMinutes: 600
        ),
        AchievementBadge(
            id: "badge_iron_discipline",
            title: "铜墙铁壁",
            description: "保持完美专注且全程 0 违规",
            icon: "🛡️",
            category: .habit,
            isHabitBadge: true
        )
    ]
}
