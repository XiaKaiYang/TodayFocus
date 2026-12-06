import Foundation

enum HomePurchaseResult: Equatable, Sendable {
    case purchased
    case equipped
    case insufficientFunds
    /// 还没到解锁的专注时长。商店里应该显示成「再专注 2 小时 15 分」，
    /// 而不是灰掉一件东西就完事 —— 灰掉是拒绝，倒计时是目标。
    case locked
    case unavailable
}

enum HomeEconomy {
    static func coins(forFocusedMinutes minutes: Int) -> Int {
        max(1, minutes)
    }

    static func sanitize(_ profile: inout HomeProfile, now: Date = Date()) {
        profile.schemaVersion = max(2, profile.schemaVersion)
        profile.coins = max(0, profile.coins)
        profile.lifetimeFocusMinutes = max(0, profile.lifetimeFocusMinutes)
        profile.lastSeenAt = now

        profile.ownedFurnitureIDs = profile.ownedFurnitureIDs.filter {
            HomeCatalog.item(id: $0) != nil || RoomCatalog.isPlaceable($0)
        }
        profile.ownedFurnitureIDs.formUnion(HomeCatalog.startingItemIDs)

        var placementsBySlot: [FurnitureSlot: PlacedFurniture] = [:]
        for placement in profile.placedFurniture {
            guard let item = HomeCatalog.item(id: placement.itemID), item.slot == placement.slot else {
                continue
            }
            placementsBySlot[placement.slot] = placement
            profile.ownedFurnitureIDs.insert(item.id)
        }

        if let deskItem = HomeCatalog.baseItem(for: .desk) {
            profile.ownedFurnitureIDs.insert(deskItem.id)
            let currentDesk = placementsBySlot[.desk].flatMap { HomeCatalog.item(id: $0.itemID) }
            if currentDesk == nil {
                placementsBySlot[.desk] = PlacedFurniture(slot: .desk, itemID: deskItem.id)
            }
        }

        profile.placedFurniture = FurnitureSlot.allCases.compactMap { placementsBySlot[$0] }

        // 自由摆放层也要清一遍：目录里已经删掉的物品留着会让 3D 渲染器找不到定义。
        profile.roomLayout = RoomLayout(
            placements: profile.roomLayout.placements.filter { RoomCatalog.isPlaceable($0.itemID) }
        )

        var seenRewardIDs = Set<UUID>()
        profile.pendingRewards = profile.pendingRewards
            .filter { reward in
                guard !profile.claimedRewardIDs.contains(reward.id), !seenRewardIDs.contains(reward.id) else {
                    return false
                }
                seenRewardIDs.insert(reward.id)
                return true
            }
            .map {
                HomeReward(
                    id: $0.id,
                    coins: max(1, $0.coins),
                    focusedMinutes: max(0, $0.focusedMinutes),
                    intention: $0.intention,
                    earnedAt: $0.earnedAt
                )
            }
            .sorted { $0.earnedAt < $1.earnedAt }

        if !profile.hasCreatedCharacter {
            profile.scene = .yard
            profile.onboardingStep = .createCharacter
        } else if profile.onboardingStep == .createCharacter {
            profile.onboardingStep = .enterHome
        }
    }

    static let infiniteCoinsThreshold = 999_999

    /// 这件家具对当前存档是否已经「出现在商店里」。
    ///
    /// 用 `lifetimeFocusMinutes` 而不是金币做门槛：金币可以攒着不花，
    /// 但专注时长是不可逆的「你已经投入了多少」。用金币当门槛，
    /// 玩家可以靠囤钱一次性跳过所有阶段。
    ///
    /// 已拥有的永远算解锁 —— 否则将来调高门槛会让老玩家丢掉已有家具。
    static func isUnlocked(_ item: FurnitureItem, profile: HomeProfile) -> Bool {
        if profile.owns(item) { return true }
        return profile.lifetimeFocusMinutes >= item.unlockMinutes
    }

    /// 还差多少分钟解锁。已解锁返回 0。
    static func minutesUntilUnlocked(_ item: FurnitureItem, profile: HomeProfile) -> Int {
        if isUnlocked(item, profile: profile) { return 0 }
        return max(0, item.unlockMinutes - profile.lifetimeFocusMinutes)
    }

    static func canAfford(_ item: FurnitureItem, profile: HomeProfile) -> Bool {
        profile.coins >= infiniteCoinsThreshold || profile.owns(item) || profile.coins >= item.price
    }

    @discardableResult
    static func enqueue(reward: HomeReward, in profile: inout HomeProfile) -> Bool {
        guard !profile.claimedRewardIDs.contains(reward.id) else {
            return false
        }
        guard !profile.pendingRewards.contains(where: { $0.id == reward.id }) else {
            return false
        }

        let sanitizedReward = HomeReward(
            id: reward.id,
            coins: max(1, reward.coins),
            focusedMinutes: max(0, reward.focusedMinutes),
            intention: reward.intention,
            earnedAt: reward.earnedAt
        )
        profile.pendingRewards.append(sanitizedReward)
        profile.lifetimeFocusMinutes += sanitizedReward.focusedMinutes
        return true
    }

    @discardableResult
    static func claim(rewardID: UUID, in profile: inout HomeProfile) -> Int {
        guard let index = profile.pendingRewards.firstIndex(where: { $0.id == rewardID }) else {
            return 0
        }
        let reward = profile.pendingRewards.remove(at: index)
        profile.claimedRewardIDs.insert(reward.id)
        profile.coins += reward.coins
        return reward.coins
    }

    @discardableResult
    static func claimAllPending(in profile: inout HomeProfile) -> Int {
        let total = profile.pendingRewards.reduce(0) { $0 + $1.coins }
        profile.claimedRewardIDs.formUnion(profile.pendingRewards.map(\.id))
        profile.coins += total
        profile.pendingRewards.removeAll()
        return total
    }

    @discardableResult
    static func purchase(_ item: FurnitureItem, in profile: inout HomeProfile) -> HomePurchaseResult {
        guard HomeCatalog.item(id: item.id) != nil else {
            return .unavailable
        }
        // 已拥有的东西随时可以重新摆上，不受解锁门槛影响。
        guard profile.owns(item) || isUnlocked(item, profile: profile) else {
            return .locked
        }

        if profile.owns(item) {
            place(item, in: &profile)
            return .equipped
        }

        if profile.coins < infiniteCoinsThreshold {
            guard profile.coins >= item.price else {
                return .insufficientFunds
            }
            profile.coins -= item.price
        }

        profile.ownedFurnitureIDs.insert(item.id)
        place(item, in: &profile)
        return .purchased
    }

    static func place(_ item: FurnitureItem, in profile: inout HomeProfile) {
        guard profile.ownedFurnitureIDs.contains(item.id) else {
            return
        }
        profile.placedFurniture.removeAll { $0.slot == item.slot }
        profile.placedFurniture.append(PlacedFurniture(slot: item.slot, itemID: item.id))

        // 书桌是固定件（专注交互的锚点），买款式只换桌面材质，不进摆放层。
        guard !RoomCatalog.fixtureItemIDs.contains(item.id) else { return }
        guard let definition = RoomCatalog.definition(id: item.id) else { return }

        // 同一个槽位已经有东西：**原位换款式**，保留玩家自己调好的位置和角度。
        // 这是"换家具"和"再买一件"的分界线 —— 前者不该把房间重新排一遍。
        let sameSlot = profile.roomLayout.placements.first { placement in
            HomeCatalog.item(id: placement.itemID)?.slot == item.slot
        }
        if var existing = sameSlot {
            existing.itemID = item.id
            profile.roomLayout.replace(existing)
            return
        }

        let spot = RoomCatalog.suggestedSpot(for: definition, in: profile.roomLayout)
        var placement = RoomPlacement(
            itemID: item.id,
            x: spot.x,
            z: spot.z,
            rotation: spot.rotation,
            elevation: spot.elevation
        )
        placement = RoomRules.snapped(placement, definition: definition, in: profile.roomLayout)
        profile.roomLayout.insert(placement)
    }
}
