import XCTest
import SwiftData
import FocusSessionCore
@testable import FocusSession

@MainActor
final class HomeGameViewModelTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "HomeGameViewModelTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testCreatorGateKeepsDeskClosedAndFreezesMovement() throws {
        let harness = try makeHarness(created: false, scene: .yard)

        XCTAssertTrue(harness.home.shouldShowCreator)
        XCTAssertEqual(harness.home.profile.onboardingStep, .createCharacter)

        harness.home.openDesk()
        XCTAssertFalse(harness.home.isDeskPanelPresented)

        let start = harness.home.characterPosition
        harness.home.handleKey(.right, isPressed: true)
        for _ in 0..<10 {
            harness.home.advance(deltaTime: 0.05)
        }
        harness.home.handleKey(.right, isPressed: false)

        XCTAssertEqual(harness.home.characterPosition, start)
    }

    func testDeskInteractionOpensPanelAndBlocksMovement() throws {
        let harness = try makeHarness(created: true, scene: .room)
        try harness.tasks.save(FocusTask(title: "整理今天的工作", estimatedMinutes: 25))
        harness.session.reloadData()

        walkToDesk(harness.home)
        XCTAssertEqual(harness.home.interaction, .sitAtDesk)

        harness.home.handleKey(.interact, isPressed: true)
        harness.home.handleKey(.interact, isPressed: false)

        XCTAssertTrue(harness.home.isDeskPanelPresented)
        XCTAssertEqual(harness.home.focusTaskSelections.count, 1)

        let frozen = harness.home.characterPosition
        harness.home.handleKey(.left, isPressed: true)
        for _ in 0..<10 {
            harness.home.advance(deltaTime: 0.05)
        }
        harness.home.handleKey(.left, isPressed: false)

        XCTAssertEqual(harness.home.characterPosition, frozen)
        XCTAssertFalse(harness.home.isWalking)
    }

    func testStartingDeskFocusSeatsCharacterAndRunsSession() throws {
        let harness = try makeHarness(created: true, scene: .room)
        try harness.tasks.save(FocusTask(title: "写晨间日记", estimatedMinutes: 25))
        harness.session.reloadData()

        walkToDesk(harness.home)
        harness.home.handleKey(.interact, isPressed: true)
        harness.home.handleKey(.interact, isPressed: false)
        let selection = try XCTUnwrap(harness.session.availableTaskSelections.first)
        harness.home.chooseDeskTask(selection)
        harness.home.setDeskDuration(5)
        harness.home.startDeskFocus()
        drainMainRunLoop()

        XCTAssertFalse(harness.home.isDeskPanelPresented)
        XCTAssertTrue(harness.home.isSeatedAtDesk)
        XCTAssertTrue(harness.home.isFocusActive)
        XCTAssertEqual(harness.home.characterPosition, HomeWorld.deskSitPoint)
        XCTAssertEqual(harness.home.characterFacing, .left)
        XCTAssertTrue(harness.home.renderState.isSitting)
        XCTAssertEqual(harness.session.sessionState.phase, .focusing)
    }

    func testFinishingDeskFocusShowsReflectionAndClaimsCoinsOnce() throws {
        var currentDate = Date(timeIntervalSince1970: 2_000_000)
        let harness = try makeHarness(created: true, scene: .room, now: { currentDate })
        try harness.tasks.save(FocusTask(title: "复盘本周", estimatedMinutes: 25))
        harness.session.reloadData()

        walkToDesk(harness.home)
        harness.home.handleKey(.interact, isPressed: true)
        harness.home.handleKey(.interact, isPressed: false)
        harness.home.chooseDeskTask(try XCTUnwrap(harness.session.availableTaskSelections.first))
        harness.home.setDeskDuration(5)
        harness.home.startDeskFocus()

        currentDate.addTimeInterval(185)
        harness.home.finishFocusNow()
        drainMainRunLoop()

        XCTAssertEqual(harness.home.sessionPhase, .reflecting)
        XCTAssertTrue(harness.home.isReflectionPresented)
        XCTAssertFalse(harness.home.isSeatedAtDesk)
        XCTAssertEqual(harness.home.characterPosition, HomeWorld.deskStandPoint)

        harness.home.selectReflectionMood(.focused)
        harness.home.submitReflection()
        drainMainRunLoop()

        XCTAssertEqual(harness.home.sessionPhase, .completed)
        XCTAssertEqual(harness.home.profile.pendingRewards.count, 1)
        XCTAssertEqual(harness.home.pendingCoins, 3)

        let reward = try XCTUnwrap(harness.home.latestSettlement)
        harness.home.claimSettlement(reward)

        XCTAssertEqual(harness.home.profile.coins, 3)
        XCTAssertEqual(harness.home.profile.pendingRewards.count, 0)
        XCTAssertFalse(harness.home.isReflectionPresented)

        let reloaded = harness.home.store.load()
        XCTAssertEqual(reloaded.coins, 3)
        XCTAssertTrue(reloaded.claimedRewardIDs.contains(reward.id))
    }

    func testSettlementEnqueueIsIdempotentAcrossClaim() throws {
        let harness = try makeHarness(created: true, scene: .room)
        let receipt = FocusSettlementReceipt(
            recordID: UUID(),
            focusedMinutes: 25,
            endedAt: Date(timeIntervalSince1970: 2_100_000),
            intention: "深度工作"
        )

        harness.home.enqueueSettlement(receipt)
        harness.home.enqueueSettlement(receipt)

        XCTAssertEqual(harness.home.profile.pendingRewards.count, 1)
        XCTAssertEqual(harness.home.pendingCoins, 25)
        XCTAssertEqual(harness.home.latestSettlement?.id, receipt.recordID)
        XCTAssertTrue(harness.home.isReflectionPresented)

        let reward = try XCTUnwrap(harness.home.latestSettlement)
        harness.home.claimSettlement(reward)
        XCTAssertEqual(harness.home.profile.coins, 25)

        harness.home.enqueueSettlement(receipt)

        XCTAssertEqual(harness.home.profile.coins, 25)
        XCTAssertEqual(harness.home.pendingCoins, 0)
        XCTAssertNil(harness.home.latestSettlement)
    }

    func testEnteringRoomAdvancesOnboardingAndPersistsScene() throws {
        let harness = try makeHarness(created: true, scene: .yard, onboarding: .enterHome)

        walkToYardDoor(harness.home)
        XCTAssertEqual(harness.home.interaction, .enterHouse)

        harness.home.handleKey(.interact, isPressed: true)
        harness.home.handleKey(.interact, isPressed: false)

        XCTAssertEqual(harness.home.scene, .room)
        XCTAssertEqual(harness.home.profile.onboardingStep, .sitAndFocus)

        let reloaded = harness.home.store.load()
        XCTAssertEqual(reloaded.scene, .room)
        XCTAssertEqual(reloaded.onboardingStep, .sitAndFocus)
    }

    func testRoomEditingMarksPlacedFurnitureOwnedAndCompletesOnboarding() throws {
        let harness = try makeHarness(created: true, scene: .room, onboarding: .buyFurniture, coins: 30)

        XCTAssertTrue(harness.home.isFurnitureOwned("bed.quilt"))
        XCTAssertFalse(harness.home.isFurnitureOwned("mds.vase2"))

        harness.home.toggleRoomEditing()
        XCTAssertTrue(harness.home.isRoomEditing)
        XCTAssertTrue(harness.home.placeRoomItem("mds.vase2"))

        XCTAssertTrue(harness.home.isFurnitureOwned("mds.vase2"))
        XCTAssertTrue(harness.home.profile.ownedFurnitureIDs.contains("mds.vase2"))
        XCTAssertEqual(harness.home.profile.onboardingStep, .done)
        XCTAssertEqual(harness.home.store.load().onboardingStep, .done)
    }

    func testFirstPersonADRotatesViewAndWForward() throws {
        let harness = try makeHarness(created: true, scene: .room)
        let home = harness.home
        home.isFirstPersonActive = true
        home.firstPersonYaw = 0.0

        // 1. 按下 A 键（左）：视角向左平滑旋转（yaw 增大）
        home.handleKey(.left, isPressed: true)
        for _ in 0..<5 {
            home.advance(deltaTime: 0.1)
        }
        XCTAssertEqual(home.firstPersonYaw, 1.2, accuracy: 1e-4, "A 键应该使第一人称视角向左转动")
        home.handleKey(.left, isPressed: false)

        // 2. 按下 D 键（右）：视角向右平滑旋转（yaw 减小）
        home.handleKey(.right, isPressed: true)
        for _ in 0..<10 {
            home.advance(deltaTime: 0.1)
        }
        XCTAssertEqual(home.firstPersonYaw, -1.2, accuracy: 1e-4, "D 键应该使第一人称视角向右转动")
        home.handleKey(.right, isPressed: false)
    }

    /// 一直走到出现目标交互为止。
    ///
    /// 以前这里是「按固定帧数走」，那是拿旧的速度 95 米/秒凑出来的。
    /// 现在速度按真实步速标定（`HomeWorld.walkSpeed`），帧数和距离直接挂钩，
    /// 写死帧数会在任何一次调参后失效，所以改成按交互条件收敛。
    private func walk(
        _ home: HomeGameViewModel,
        keys: [HomeGameKey],
        until interaction: HomeInteraction,
        maxFrames: Int = 600
    ) {
        for key in keys {
            home.handleKey(key, isPressed: true)
        }
        for _ in 0..<maxFrames {
            home.advance(deltaTime: 0.05)
            if home.interaction == interaction {
                break
            }
        }
        for key in keys {
            home.handleKey(key, isPressed: false)
        }
    }

    private func walkToDesk(_ home: HomeGameViewModel) {
        walk(home, keys: [.up, .left], until: .sitAtDesk)
    }

    private func walkToYardDoor(_ home: HomeGameViewModel) {
        walk(home, keys: [.up, .right], until: .enterHouse)
    }

    private func drainMainRunLoop() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    private func makeHarness(
        created: Bool,
        scene: HomeScene,
        onboarding: HomeOnboardingStep? = nil,
        coins: Int = 0,
        now: @escaping () -> Date = Date.init
    ) throws -> (
        home: HomeGameViewModel,
        session: CurrentSessionViewModel,
        tasks: TasksRepository
    ) {
        var profile = HomeProfile.fresh(now: now())
        profile.hasCreatedCharacter = created
        profile.scene = scene
        profile.coins = coins
        profile.onboardingStep = onboarding ?? (created ? .done : .createCharacter)

        let store = HomeProfileStore(defaults: defaults, now: now)
        XCTAssertTrue(store.save(profile))

        let container = try FocusSessionModelContainer.makeInMemory()
        let context = ModelContext(container)
        let focusRepository = FocusSessionRepository(modelContext: context)
        let tasksRepository = TasksRepository(modelContext: context)
        let session = CurrentSessionViewModel(
            snapshotStore: nil,
            focusSessionRepository: focusRepository,
            tasksRepository: tasksRepository,
            now: now
        )
        let home = HomeGameViewModel(store: store, session: session, now: now())
        session.onFocusSettled = { [weak home] receipt in
            home?.enqueueSettlement(receipt)
        }
        return (home, session, tasksRepository)
    }
}
