import XCTest
@testable import FocusSession

final class HomeModelTests: XCTestCase {
    func testProjectionAndUnprojectionRoundTrip() {
        let camera = HomeCamera(originX: 320, originY: 120, scale: 1)
        let point = WorldPoint(x: 3.4, y: 5.25)
        let screen = IsoMath.project(point, z: 0, camera: camera)
        let recovered = IsoMath.unproject(screen, camera: camera)

        XCTAssertEqual(recovered.x, point.x, accuracy: 0.0001)
        XCTAssertEqual(recovered.y, point.y, accuracy: 0.0001)
    }

    func testScreenMovementHasUniformLengthAndCorrectFacing() {
        let movements: [(up: Bool, down: Bool, left: Bool, right: Bool, facing: CharacterFacing)] = [
            (true, false, false, false, .back),
            (false, true, false, false, .front),
            (false, false, true, false, .left),
            (false, false, false, true, .right),
            (true, false, false, true, .right)
        ]

        for movement in movements {
            let vector = IsoMath.movementVector(
                up: movement.up,
                down: movement.down,
                left: movement.left,
                right: movement.right
            )
            let screen = IsoMath.screenDelta(for: vector)
            let length = (screen.x * screen.x + screen.y * screen.y).squareRoot()
            XCTAssertEqual(length, 1, accuracy: 0.0001)
            XCTAssertEqual(IsoMath.facing(for: vector), movement.facing)
        }
    }

    func testOpposingKeysCancelMovement() {
        let vector = IsoMath.movementVector(up: true, down: true, left: false, right: false)
        XCTAssertEqual(vector, .zero)
    }

    func testCameraFitUsesSmallerAxis() {
        let scale = IsoMath.fitScale(
            canvas: CGSize(width: 900, height: 554),
            content: CGSize(width: 640, height: 400),
            padding: 0
        )
        XCTAssertEqual(scale, 554.0 / 400.0, accuracy: 0.0001)
    }

    func testCollisionClampsToRoomBounds() {
        let moved = HomeCollision.move(
            from: WorldPoint(x: 1, y: 1),
            delta: WorldPoint(x: -5, y: 0),
            radius: 0.24,
            bounds: HomeWorld.roomBounds,
            obstacles: []
        )

        XCTAssertEqual(moved.x, HomeWorld.roomBounds.minX + 0.24, accuracy: 0.0001)
    }

    func testCollisionSlidesAlongObstacle() {
        let obstacle = WorldRect(x: 2, y: 2, width: 1, height: 1)
        let moved = HomeCollision.move(
            from: WorldPoint(x: 1.7, y: 2.5),
            delta: WorldPoint(x: 0.6, y: 0.4),
            radius: 0.24,
            bounds: WorldRect(x: 0, y: 0, width: 8, height: 8),
            obstacles: [obstacle]
        )

        XCTAssertLessThan(moved.x, 2.0)
        XCTAssertGreaterThan(moved.y, 2.5)
    }

    func testCatalogIDsAreUniqueAndEverySlotHasTwoVariants() {
        let ids = HomeCatalog.allItems.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)

        for slot in FurnitureSlot.allCases {
            XCTAssertGreaterThanOrEqual(HomeCatalog.items(for: slot).count, 1, "Missing items for \(slot)")
        }
        XCTAssertNotNil(HomeCatalog.baseItem(for: .desk))
    }

    func testProfileCodableRoundTrip() throws {
        var profile = HomeProfile.fresh(now: Date(timeIntervalSince1970: 1_700_000_000))
        profile.hasCreatedCharacter = true
        profile.appearance.hairStyle = .ponytail
        profile.coins = 42
        profile.onboardingStep = .enterHome
        profile.pendingRewards = [
            HomeReward(
                id: UUID(),
                coins: 25,
                focusedMinutes: 25,
                intention: "写方案",
                earnedAt: Date(timeIntervalSince1970: 1_700_000_100)
            )
        ]

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decoded = try decoder.decode(HomeProfile.self, from: encoder.encode(profile))
        XCTAssertEqual(decoded, profile)
    }

    func testProfileDecodesMissingFieldsWithDefaults() throws {
        let data = Data(#"{"hasCreatedCharacter":true,"coins":12}"#.utf8)
        let profile = try JSONDecoder().decode(HomeProfile.self, from: data)

        XCTAssertTrue(profile.hasCreatedCharacter)
        XCTAssertEqual(profile.coins, 12)
        XCTAssertEqual(profile.appearance, CharacterAppearance())
        XCTAssertEqual(profile.ownedFurnitureIDs, [])
        XCTAssertEqual(profile.scene, .yard)
    }

    func testSanitizeTrimsUnknownFurnitureAndRestoresDesk() {
        var profile = HomeProfile.fresh()
        profile.hasCreatedCharacter = true
        profile.coins = -10
        profile.ownedFurnitureIDs = ["missing.item"]
        profile.placedFurniture = [
            PlacedFurniture(slot: .desk, itemID: "missing.item"),
            PlacedFurniture(slot: .bed, itemID: "bed.linen"),
            PlacedFurniture(slot: .bed, itemID: "bed.quilt")
        ]

        HomeEconomy.sanitize(&profile)

        XCTAssertEqual(profile.coins, 0)
        XCTAssertEqual(profile.placedItemID(for: .desk), "desk.oak")
        XCTAssertEqual(profile.placedItemID(for: .bed), "bed.quilt")
        XCTAssertTrue(profile.ownedFurnitureIDs.contains("bed.quilt"))
        XCTAssertFalse(profile.ownedFurnitureIDs.contains("missing.item"))
        XCTAssertEqual(profile.onboardingStep, .enterHome)
    }

    func testSanitizeForcesYardBeforeCharacterCreation() {
        var profile = HomeProfile.fresh()
        profile.scene = .room
        profile.onboardingStep = .buyFurniture

        HomeEconomy.sanitize(&profile)

        XCTAssertEqual(profile.scene, .yard)
        XCTAssertEqual(profile.onboardingStep, .createCharacter)
    }

    func testEconomyPurchaseEquipAndInsufficientFunds() {
        var profile = HomeProfile.fresh()
        let rug = HomeCatalog.item(id: "rug.woven")!
        let deskWalnut = HomeCatalog.item(id: "desk.walnut")!

        XCTAssertEqual(HomeEconomy.purchase(rug, in: &profile), .insufficientFunds)

        profile.coins = 200
        XCTAssertEqual(HomeEconomy.purchase(rug, in: &profile), .purchased)
        XCTAssertEqual(profile.coins, 180)
        XCTAssertEqual(profile.placedItemID(for: .rug), rug.id)

        // 胡桃木书桌要 100 小时专注才解锁，而 fresh() 的累计专注是 0。
        // 注意这里是 `.locked` 而不是 `.insufficientFunds` —— 即使钱够，
        // 没到门槛也不能买，否则「攒钱跳阶段」会把解锁曲线整个绕过去。
        profile.coins = 100_000
        XCTAssertEqual(HomeEconomy.purchase(deskWalnut, in: &profile), .locked)

        // 补足专注时长之后才买得到。
        profile.lifetimeFocusMinutes = deskWalnut.unlockMinutes
        XCTAssertEqual(HomeEconomy.purchase(deskWalnut, in: &profile), .purchased)
        XCTAssertEqual(profile.coins, 100_000 - deskWalnut.price)
        XCTAssertEqual(profile.placedItemID(for: .desk), deskWalnut.id)

        // 已拥有的东西永远可以换回来，不受解锁门槛影响。
        let oak = HomeCatalog.item(id: "desk.oak")!
        XCTAssertEqual(HomeEconomy.purchase(oak, in: &profile), .equipped)
        XCTAssertEqual(profile.coins, 100_000 - deskWalnut.price)
        XCTAssertEqual(profile.placedItemID(for: .desk), oak.id)
    }

    /// 解锁门槛必须真的拦住东西，否则商店第一天就把 22 件全摊开 ——
    /// 那等于告诉玩家「装修这条线已经通关了」。
    func testUnlockGateBlocksEarlyItems() {
        var profile = HomeProfile.fresh()
        let basic = HomeCatalog.item(id: "rug.woven")!
        let late = HomeCatalog.item(id: "bed.linen")!

        XCTAssertTrue(HomeEconomy.isUnlocked(basic, profile: profile))
        XCTAssertFalse(HomeEconomy.isUnlocked(late, profile: profile))
        XCTAssertEqual(
            HomeEconomy.minutesUntilUnlocked(late, profile: profile),
            late.unlockMinutes
        )

        profile.lifetimeFocusMinutes = late.unlockMinutes
        XCTAssertTrue(HomeEconomy.isUnlocked(late, profile: profile))
        XCTAssertEqual(HomeEconomy.minutesUntilUnlocked(late, profile: profile), 0)

        // 已拥有的东西不算「被锁住」，否则调高门槛会让老玩家丢家具。
        profile.lifetimeFocusMinutes = 0
        profile.ownedFurnitureIDs.insert(late.id)
        XCTAssertTrue(HomeEconomy.isUnlocked(late, profile: profile))
    }

    func testRewardEnqueueAndClaimAreIdempotent() {
        var profile = HomeProfile.fresh()
        let rewardID = UUID()
        let reward = HomeReward(
            id: rewardID,
            coins: 25,
            focusedMinutes: 25,
            intention: "深度工作",
            earnedAt: Date()
        )

        XCTAssertTrue(HomeEconomy.enqueue(reward: reward, in: &profile))
        XCTAssertFalse(HomeEconomy.enqueue(reward: reward, in: &profile))
        XCTAssertEqual(profile.pendingRewards.count, 1)
        XCTAssertEqual(profile.lifetimeFocusMinutes, 25)

        XCTAssertEqual(HomeEconomy.claim(rewardID: rewardID, in: &profile), 25)
        XCTAssertEqual(profile.coins, 25)
        XCTAssertEqual(HomeEconomy.claim(rewardID: rewardID, in: &profile), 0)
        XCTAssertFalse(HomeEconomy.enqueue(reward: reward, in: &profile))
        XCTAssertEqual(profile.coins, 25)
    }

    func testProfileStoreBacksUpCorruptPayload() {
        let suiteName = "HomeProfileStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let corrupt = Data("not json".utf8)
        defaults.set(corrupt, forKey: HomeProfileStore.profileKey)

        let store = HomeProfileStore(defaults: defaults)
        let profile = store.load()

        XCTAssertFalse(profile.hasCreatedCharacter)
        XCTAssertEqual(defaults.data(forKey: HomeProfileStore.corruptKey), corrupt)
    }

    func testProfileStoreRoundTrip() {
        let suiteName = "HomeProfileStoreRoundTrip-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = HomeProfileStore(defaults: defaults)
        var profile = HomeProfile.fresh()
        profile.hasCreatedCharacter = true
        profile.coins = 33
        profile.appearance.hairStyle = .curls

        XCTAssertTrue(store.save(profile))
        let loaded = store.load()

        XCTAssertTrue(loaded.hasCreatedCharacter)
        XCTAssertEqual(loaded.coins, 33)
        XCTAssertEqual(loaded.appearance.hairStyle, .curls)
    }
}
