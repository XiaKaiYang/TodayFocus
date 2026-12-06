import Foundation

final class HomeProfileStore {
    static let profileKey = "todayfocus.home_game.profile.v1"
    static let corruptKey = "todayfocus.home_game.profile.corrupt"

    private let defaults: UserDefaults
    private let now: () -> Date

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
    }

    func load() -> HomeProfile {
        guard let data = defaults.data(forKey: Self.profileKey) else {
            return HomeProfile.fresh(now: now())
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            var profile = try decoder.decode(HomeProfile.self, from: data)
            HomeEconomy.sanitize(&profile, now: now())
            // 房间尺度改过（9 × 8 → 6.6 × 5.2），存档里的绝对坐标要重新收进新房间，
            // 否则老玩家会看到家具飘在墙外。
            profile.roomLayout = profile.roomLayout.fittedToCurrentRoom()
            // 迁移可能改过布局（v5 的「回正」），把 2D 那套槽位视图重新投影一遍，
            // 别让两个渲染器看到的不是同一间屋子。
            profile.syncLegacySlots()
            return profile
        } catch {
            defaults.set(data, forKey: Self.corruptKey)
            return HomeProfile.fresh(now: now())
        }
    }

    @discardableResult
    func save(_ profile: HomeProfile) -> Bool {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        do {
            let data = try encoder.encode(profile)
            defaults.set(data, forKey: Self.profileKey)
            return true
        } catch {
            return false
        }
    }

    func reset() {
        defaults.removeObject(forKey: Self.profileKey)
        defaults.removeObject(forKey: Self.corruptKey)
    }
}
