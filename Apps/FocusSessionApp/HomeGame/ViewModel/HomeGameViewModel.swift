import Combine
import FocusSessionCore
import Foundation

enum HomeGameKey: Hashable, Sendable {
    case up
    case down
    case left
    case right
    case interact
}

@MainActor
final class HomeGameViewModel: ObservableObject {
    @Published private(set) var profile: HomeProfile
    @Published private(set) var scene: HomeScene
    @Published private(set) var characterPosition: WorldPoint
    @Published private(set) var characterFacing: CharacterFacing = .front
    @Published private(set) var isWalking = false
    @Published private(set) var interaction: HomeInteraction?
    @Published private(set) var isNight = false
    @Published private(set) var toast: String?
    @Published var isCreatorPresented = false
    @Published private(set) var isDeskPanelPresented = false
    @Published private(set) var isReflectionPresented = false
    @Published private(set) var isSeatedAtDesk = false
    @Published private(set) var sessionPhase: SessionPhase = .idle
    @Published private(set) var focusRemainingText = "25:00"
    @Published private(set) var focusProgress = 0.0
    @Published private(set) var focusTaskSelections: [CurrentSessionTaskSelection] = []
    @Published private(set) var focusDurationMinutes = 25
    @Published private(set) var sessionError: String?
    @Published private(set) var latestSettlement: HomeReward?
    @Published private(set) var reflectionMood: SessionReflectionMood?
    @Published var deskQuickTaskTitle = ""
    @Published var isFirstPersonActive: Bool = false
    @Published var firstPersonYaw: Double = .pi / 4

    /// 保持向后兼容历史自由视角别名
    var isOrbitCameraActive: Bool {
        get { isFirstPersonActive }
        set { isFirstPersonActive = newValue }
    }

    func toggleFirstPersonCamera() {
        isFirstPersonActive.toggle()
        let label = isFirstPersonActive ? "已切换至角色第一人称视角（W/S 前后移动，A/D 旋转视角）" : "已恢复 2.5D 等距全景视角"
        showToast(label)
    }

    func toggleOrbitCamera() {
        toggleFirstPersonCamera()
    }

    // MARK: - 装修模式

    var canEditRoom: Bool {
        scene == .room && profile.hasCreatedCharacter && !isFocusActive && !shouldShowCreator
    }

    func toggleRoomEditing() {
        guard canEditRoom else {
            showToast(scene == .room ? "先把这一程专注走完" : "回到房间里才能装修")
            return
        }
        if isRoomEditing {
            isRoomEditing = false
            roomEditor.endEditing()
            showToast("装修完成，屋子记住了")
        } else {
            releaseAllKeys()
            if isFirstPersonActive {
                isFirstPersonActive = false
            }
            isRoomEditing = true
            roomEditor.beginEditing()
            showToast("拖一拖家具，摆成你想要的样子")
        }
    }

    @discardableResult
    func placeRoomItem(_ itemID: String) -> Bool {
        guard isRoomEditing else { return false }
        let placed = roomEditor.place(itemID: itemID)
        if placed {
            var changed = false
            if !profile.ownedFurnitureIDs.contains(itemID) {
                profile.ownedFurnitureIDs.insert(itemID)
                changed = true
            }
            if profile.onboardingStep == .buyFurniture {
                profile.onboardingStep = .done
                changed = true
            }
            if changed {
                save()
            }
        } else if let issue = roomEditor.issue {
            showToast(issue.message)
        }
        return placed
    }

    func rotateSelectedRoomItem() {
        guard isRoomEditing else { return }
        if !roomEditor.rotateSelected(by: 45), let issue = roomEditor.issue {
            showToast(issue.message)
        }
    }

    func deleteSelectedRoomItem() {
        guard isRoomEditing else { return }
        _ = roomEditor.deleteSelected()
    }

    func duplicateSelectedRoomItem() {
        guard isRoomEditing else { return }
        if !roomEditor.duplicateSelected(), let issue = roomEditor.issue {
            showToast(issue.message)
        }
    }

    func mirrorSelectedRoomItem() {
        guard isRoomEditing else { return }
        _ = roomEditor.mirrorSelected()
    }

    func recolorSelectedRoomItem(_ hex: String?) {
        guard isRoomEditing else { return }
        _ = roomEditor.recolorSelected(hex: hex)
    }

    func undoRoomEdit() {
        guard isRoomEditing else { return }
        roomEditor.undo()
    }

    /// 一键把家具摆回设计坐标。桌子上的显示器、键盘、主机、音箱会跟着回到桌面上。
    func tidyUpRoom() {
        guard isRoomEditing else { return }
        if roomEditor.tidyUp() {
            showToast("已经摆回整齐的样子了，不满意可以撤销")
        } else {
            showToast("屋子本来就挺整齐")
        }
    }

    func redoRoomEdit() {
        guard isRoomEditing else { return }
        roomEditor.redo()
    }

    /// 玩家是否拥有该家具（已在 `ownedFurnitureIDs` 中记录、属于初始自带家具或当前已摆放在房间内）。
    func isFurnitureOwned(_ itemID: String) -> Bool {
        profile.ownedFurnitureIDs.contains(itemID)
            || RoomFixture.spec(itemID: itemID) != nil
            || !roomEditor.layout.all(itemID: itemID).isEmpty
    }

    let store: HomeProfileStore
    let session: CurrentSessionViewModel?
    /// 装修模式的状态机。渲染器只读它的 `layout`，所有修改都从它走。
    let roomEditor: RoomEditor
    @Published private(set) var isRoomEditing = false

    private var pressedKeys: Set<HomeGameKey> = []
    private var walkPhase = 0.0
    private var elapsed = 0.0
    private var lastDaylightCheck = 0.0
    private var dayNightOverride: Bool? = nil
    private var toastTask: Task<Void, Never>?
    private var sessionCancellables = Set<AnyCancellable>()

    init(
        store: HomeProfileStore = HomeProfileStore(),
        session: CurrentSessionViewModel? = nil,
        now: Date = Date()
    ) {
        self.store = store
        self.session = session
        let loaded = store.load()
        profile = loaded
        roomEditor = RoomEditor(layout: loaded.roomLayout)
        scene = loaded.scene
        let layout = HomeWorld.layout(for: loaded.scene)
        characterPosition = layout.spawnPoint
        isNight = Self.isNight(at: now)
        interaction = HomeWorld.interaction(in: loaded.scene, at: layout.spawnPoint)
        bindSession()

        // 调试钩子：`/tmp/wb_creator` 存在就启动进更衣室。
        // 房间里角色只有 120px 高，腰饰这种 6cm 的零件在上面不到 5 个像素，
        // 想看清必须用更衣室那块大预览。走「镜子」交互要先用 WASD 把角色挪过去，
        // 截图核对时每次都要重来一遍 —— 不值得。
        //
        // 为什么用文件而不是环境变量：`open -a` 不把 shell 的 env 传给 GUI 进程，
        // `launchctl setenv` 又要 root（"Not privileged to set domain environment"）。
        // 而 GUI 进程只能由 `open` 拉起才有窗口，直接跑二进制不建窗口。
        if FileManager.default.fileExists(atPath: "/tmp/wb_creator") {
            isCreatorPresented = true
        }

        // 一次操作提交（松手 / 删除 / 换色 / 撤销）就落盘。
        // 拖动过程中不落盘 —— 那是每帧几十次的写入，磁盘扛不住。
        roomEditor.onCommit = { [weak self] layout, _ in
            self?.persistRoomLayout(layout)
        }
    }

    private func persistRoomLayout(_ layout: RoomLayout) {
        profile.roomLayout = layout
        profile.syncLegacySlots()
        save()
        rescueCharacterIfStuck()
    }

    /// 装修之后人物可能正好被新家具盖住，原地卡死。
    /// 这里找一个最近的合法落点把人挪出来；找不到就保持原位，不硬塞。
    private func rescueCharacterIfStuck() {
        guard scene == .room else { return }
        let sceneLayout = HomeWorld.layout(for: scene)
        let obstacles = HomeWorld.collisionRects(layout: roomEditor.layout, scene: scene)
        guard let free = HomeCollision.nearestFreePoint(
            to: characterPosition,
            radius: HomeWorld.characterRadius,
            bounds: sceneLayout.bounds,
            obstacles: obstacles
        ) else {
            return
        }
        if free != characterPosition {
            characterPosition = free
        }
    }

    var renderState: HomeSceneRenderState {
        HomeSceneRenderState(
            profile: profile,
            scene: scene,
            characterPosition: characterPosition,
            characterFacing: characterFacing,
            isWalking: isWalking,
            isSitting: isSeatedAtDesk,
            isWorking: isSeatedAtDesk
                && (sessionPhase == .focusing || sessionPhase == .focusPaused),
            walkPhase: walkPhase,
            time: elapsed,
            isNight: isNight,
            showCharacter: true
        )
    }

    var isFocusActive: Bool {
        sessionPhase == .focusing || sessionPhase == .focusPaused
    }

    var isFocusPaused: Bool {
        sessionPhase == .focusPaused
    }

    var needsReflection: Bool {
        session?.showReflectionComposer == true
    }

    var pendingCoins: Int {
        profile.pendingCoins
    }

    var onboardingHint: String? {
        switch profile.onboardingStep {
        case .createCharacter:
            return nil
        case .enterHome:
            return "走到门口，按 E 进屋"
        case .sitAndFocus:
            return "走到书桌旁，按 E 坐下专注"
        case .claimReward:
            return "专注结束后，在房间里收下金币"
        case .buyFurniture:
            return "攒够金币，挑一件喜欢的家具"
        case .done:
            return nil
        }
    }

    var timeOfDayLabel: String {
        isNight ? "夜晚" : "黄昏"
    }

    func toggleDayNight() {
        let next = !(dayNightOverride ?? isNight)
        dayNightOverride = next
        isNight = next
    }

    var timeOfDaySymbol: String {
        isNight ? "moon.stars.fill" : "sun.max.fill"
    }

    var locationTitle: String {
        scene == .room ? "小屋内" : "小屋外 · 院子"
    }

    var locationSymbol: String {
        scene == .room ? "lamp.floor.fill" : "house.lodge.fill"
    }

    var hintText: String {
        interaction?.prompt ?? "在屋子和院子里随处走走"
    }

    var isPanelPresented: Bool {
        shouldShowCreator
            || isDeskPanelPresented
            || isReflectionPresented
            || isSeatedAtDesk
            || isRoomEditing
    }

    var creatorMode: CharacterCreatorMode {
        profile.hasCreatedCharacter ? .edit : .create
    }

    var shouldShowCreator: Bool {
        !profile.hasCreatedCharacter || isCreatorPresented
    }

    func advance(deltaTime: Double) {
        let step = min(max(deltaTime, 0), 0.1)
        elapsed += step

        if elapsed - lastDaylightCheck > 4 {
            lastDaylightCheck = elapsed
            if let override = dayNightOverride {
                if isNight != override {
                    isNight = override
                }
            } else {
                let night = Self.isNight(at: Date())
                if night != isNight {
                    isNight = night
                }
            }
        }

        guard !isPanelPresented, !isRoomEditing else {
            if isWalking {
                isWalking = false
            }
            walkPhase = 0
            return
        }

        if isSeatedAtDesk {
            // 坐在书桌前：第一人称下 A 键向左转，D 键向右转视角环视周围，但不能走动
            if isFirstPersonActive {
                let turnSpeed: Double = 2.4
                if pressedKeys.contains(.left) {
                    firstPersonYaw += turnSpeed * step // A 键向左转
                }
                if pressedKeys.contains(.right) {
                    firstPersonYaw -= turnSpeed * step // D 键向右转
                }
                if firstPersonYaw > .pi {
                    firstPersonYaw -= 2 * .pi
                } else if firstPersonYaw < -.pi {
                    firstPersonYaw += 2 * .pi
                }
            }
            if isWalking {
                isWalking = false
            }
            walkPhase = 0
            return
        }

        if isFirstPersonActive {
            // 第一人称模式：
            // A 键向左旋转视角，D 键向右旋转视角
            let turnSpeed: Double = 2.4 // 弧度/秒 (~137.5°/s，转动平滑敏捷)
            if pressedKeys.contains(.left) {
                firstPersonYaw += turnSpeed * step // A 键向左转
            }
            if pressedKeys.contains(.right) {
                firstPersonYaw -= turnSpeed * step // D 键向右转
            }

            if firstPersonYaw > .pi {
                firstPersonYaw -= 2 * .pi
            } else if firstPersonYaw < -.pi {
                firstPersonYaw += 2 * .pi
            }

            // W / S 沿着摄像机朝向直进 / 直退
            var forwardDir = 0.0
            if pressedKeys.contains(.up) { forwardDir += 1.0 }
            if pressedKeys.contains(.down) { forwardDir -= 1.0 }

            if forwardDir == 0 {
                if isWalking {
                    isWalking = false
                }
                walkPhase = 0
            } else {
                let forwardX = sin(firstPersonYaw) * forwardDir
                let forwardY = cos(firstPersonYaw) * forwardDir
                let sceneLayout = HomeWorld.layout(for: scene)
                let obstacles = HomeWorld.collisionRects(
                    layout: roomEditor.layout,
                    scene: scene
                )
                let speed = HomeWorld.walkSpeed
                let next = HomeCollision.move(
                    from: characterPosition,
                    delta: WorldPoint(
                        x: forwardX * speed * step,
                        y: forwardY * speed * step
                    ),
                    radius: HomeWorld.characterRadius,
                    bounds: sceneLayout.bounds,
                    obstacles: obstacles
                )
                if next != characterPosition {
                    characterPosition = next
                    walkPhase += step * HomeWorld.walkPhaseRate
                }
                if !isWalking {
                    isWalking = true
                }
                let facing = IsoMath.facing(for: WorldPoint(x: forwardX, y: forwardY))
                if facing != characterFacing {
                    characterFacing = facing
                }
            }
        } else {
            let movement = IsoMath.movementVector(
                up: pressedKeys.contains(.up),
                down: pressedKeys.contains(.down),
                left: pressedKeys.contains(.left),
                right: pressedKeys.contains(.right)
            )

            if movement == .zero {
                if isWalking {
                    isWalking = false
                }
                walkPhase = 0
            } else {
                let sceneLayout = HomeWorld.layout(for: scene)
                let obstacles = HomeWorld.collisionRects(
                    layout: roomEditor.layout,
                    scene: scene
                )
                // 斜向不能更快：movementVector 给的是对角线方向的单位向量，
                // 但分量各为 0.707，直接乘速度会让斜走慢一半，这里统一回单位长度。
                let magnitude = (movement.x * movement.x + movement.y * movement.y).squareRoot()
                let normalize = magnitude > 1e-6 ? 1 / magnitude : 0
                let speed = HomeWorld.walkSpeed
                let next = HomeCollision.move(
                    from: characterPosition,
                    delta: WorldPoint(
                        x: movement.x * normalize * speed * step,
                        y: movement.y * normalize * speed * step
                    ),
                    radius: HomeWorld.characterRadius,
                    bounds: sceneLayout.bounds,
                    obstacles: obstacles
                )
                if next != characterPosition {
                    characterPosition = next
                    walkPhase += step * HomeWorld.walkPhaseRate
                }
                if !isWalking {
                    isWalking = true
                }
                let facing = IsoMath.facing(for: movement)
                if facing != characterFacing {
                    characterFacing = facing
                }
            }
        }

        let currentInteraction = HomeWorld.interaction(
            in: scene,
            at: characterPosition,
            layout: roomEditor.layout
        )
        if currentInteraction != interaction {
            interaction = currentInteraction
        }
    }

    func handleKey(_ key: HomeGameKey, isPressed: Bool) {
        if isPressed {
            let wasPressed = pressedKeys.contains(key)
            pressedKeys.insert(key)
            guard !wasPressed, key == .interact else {
                return
            }
            performInteraction()
        } else {
            pressedKeys.remove(key)
        }
    }

    func releaseAllKeys() {
        pressedKeys.removeAll()
        if isWalking {
            isWalking = false
        }
        walkPhase = 0
    }

    func performInteraction() {
        switch interaction {
        case .enterHouse:
            enterRoom()
        case .exitHouse:
            exitRoom()
        case .openMirror:
            releaseAllKeys()
            isCreatorPresented = true
        case .sitAtDesk:
            openDesk()
        case nil:
            break
        }
    }

    func openDesk() {
        guard profile.hasCreatedCharacter else {
            return
        }
        guard let session else {
            showToast("专注引擎还没有准备好")
            return
        }
        releaseAllKeys()

        if session.showReflectionComposer {
            isReflectionPresented = true
            return
        }

        switch session.sessionState.phase {
        case .focusing, .focusPaused:
            sitAtDesk()
            showToast("继续这一程专注")
        case .reflecting:
            isReflectionPresented = true
        case .idle, .breakRunning, .breakPaused, .completed, .abandoned:
            session.reloadData()
            focusTaskSelections = session.availableTaskSelections
            focusDurationMinutes = session.durationMinutes
            sessionError = session.errorMessage
            isDeskPanelPresented = true
        }
    }

    func closeDeskPanel() {
        isDeskPanelPresented = false
        sessionError = nil
    }

    func chooseDeskTask(_ selection: CurrentSessionTaskSelection) {
        guard let session else { return }
        session.selectTask(selection)
        focusDurationMinutes = session.durationMinutes
        sessionError = session.errorMessage
    }

    func setDeskDuration(_ minutes: Int) {
        guard let session else { return }
        session.setDurationMinutes(minutes)
        focusDurationMinutes = session.durationMinutes
    }

    func createQuickTaskForDesk() {
        let trimmed = deskQuickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let session else { return }
        session.createAndSelectQuickTodayTask(title: trimmed)
        deskQuickTaskTitle = ""
        focusTaskSelections = session.availableTaskSelections
        focusDurationMinutes = session.durationMinutes
        sessionError = session.errorMessage
    }

    func startDeskFocus() {
        guard let session else { return }
        if session.selectedTaskSelection == nil,
           !deskQuickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            createQuickTaskForDesk()
        }
        guard session.selectedTaskSelection != nil else {
            sessionError = session.availableTaskSelections.isEmpty
                ? "先在「今日」里安排一件事，或者在这里写一件。"
                : "先选一件今天想做的事。"
            return
        }

        session.setDurationMinutes(focusDurationMinutes)
        session.startSession()
        guard session.sessionState.phase == .focusing else {
            sessionError = session.errorMessage ?? "没能开始专注。"
            return
        }

        sessionError = nil
        isDeskPanelPresented = false
        sitAtDesk()
        if profile.onboardingStep == .createCharacter || profile.onboardingStep == .enterHome || profile.onboardingStep == .sitAndFocus {
            profile.onboardingStep = .sitAndFocus
            save()
        }
        showToast("坐下来，慢慢开始")
    }

    func pauseOrResumeFocus() {
        guard let session else { return }
        if session.canResumeSession {
            session.resumeSession()
        } else if session.canPauseSession {
            session.pauseSession()
        }
    }

    func finishFocusNow() {
        guard let session, session.canFinishSession else { return }
        session.finishSession()
    }

    func selectReflectionMood(_ mood: SessionReflectionMood) {
        session?.selectReflectionMood(mood)
        reflectionMood = session?.selectedReflectionMood
    }

    func submitReflection() {
        guard let session else { return }
        session.submitReflection()
        sessionError = session.errorMessage
        reflectionMood = session.selectedReflectionMood
    }

    func dismissReflectionPanel() {
        isReflectionPresented = false
    }

    func reopenReflectionPanel() {
        if needsReflection || latestSettlement != nil || !profile.pendingRewards.isEmpty {
            isReflectionPresented = true
        }
    }

    func claimSettlement(_ reward: HomeReward) {
        let coins = HomeEconomy.claim(rewardID: reward.id, in: &profile)
        latestSettlement = nil
        isReflectionPresented = false
        guard coins > 0 else { return }
        if profile.onboardingStep == .claimReward {
            profile.onboardingStep = .done
        }
        save()
        showToast("收下 \(coins) 枚金币")
    }

    func claimAllPendingRewards() {
        guard !profile.pendingRewards.isEmpty else { return }
        let total = HomeEconomy.claimAllPending(in: &profile)
        latestSettlement = nil
        isReflectionPresented = false
        if profile.onboardingStep == .claimReward {
            profile.onboardingStep = .done
        }
        save()
        showToast("收下 \(total) 枚金币")
    }

    func enqueueSettlement(_ receipt: FocusSettlementReceipt) {
        let reward = HomeReward(
            id: receipt.recordID,
            coins: HomeEconomy.coins(forFocusedMinutes: receipt.focusedMinutes),
            focusedMinutes: receipt.focusedMinutes,
            intention: receipt.intention,
            earnedAt: receipt.endedAt
        )
        _ = HomeEconomy.enqueue(reward: reward, in: &profile)
        if let pending = profile.pendingRewards.first(where: { $0.id == receipt.recordID }) {
            latestSettlement = pending
            isReflectionPresented = true
        }
        if profile.onboardingStep == .sitAndFocus || profile.onboardingStep == .enterHome {
            profile.onboardingStep = .claimReward
        }
        save()
    }

    func confirmAppearance(_ appearance: CharacterAppearance) {
        releaseAllKeys()
        if profile.hasCreatedCharacter {
            profile.appearance = appearance
            save()
        } else {
            profile.appearance = appearance
            profile.hasCreatedCharacter = true
            profile.onboardingStep = .enterHome
            profile.scene = .yard
            scene = .yard
            characterPosition = HomeWorld.yardSpawn
            characterFacing = .front
            isWalking = false
            walkPhase = 0
            interaction = HomeWorld.interaction(in: .yard, at: HomeWorld.yardSpawn)
            save()
            showToast("从今天开始，这里就是你的家")
        }
        isCreatorPresented = false
    }

    func cancelAppearanceEditing() {
        isCreatorPresented = false
    }

    func save() {
        profile.scene = scene
        store.save(profile)
    }

    private func bindSession() {
        guard let session else { return }
        sessionPhase = session.sessionState.phase
        focusRemainingText = session.remainingTimeDisplay
        focusProgress = session.currentProgress
        focusTaskSelections = session.availableTaskSelections
        focusDurationMinutes = session.durationMinutes
        sessionError = session.errorMessage
        reflectionMood = session.selectedReflectionMood

        session.$sessionState
            .map(\.phase)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] phase in
                self?.applySessionPhase(phase)
            }
            .store(in: &sessionCancellables)

        session.$remainingTimeDisplay
            .receive(on: RunLoop.main)
            .sink { [weak self] value in
                self?.focusRemainingText = value
            }
            .store(in: &sessionCancellables)

        session.$currentProgress
            .receive(on: RunLoop.main)
            .sink { [weak self] value in
                self?.focusProgress = value
            }
            .store(in: &sessionCancellables)

        session.$availableTaskSelections
            .receive(on: RunLoop.main)
            .sink { [weak self] selections in
                self?.focusTaskSelections = selections
            }
            .store(in: &sessionCancellables)

        session.$durationMinutes
            .receive(on: RunLoop.main)
            .sink { [weak self] minutes in
                self?.focusDurationMinutes = minutes
            }
            .store(in: &sessionCancellables)

        session.$errorMessage
            .receive(on: RunLoop.main)
            .sink { [weak self] message in
                self?.sessionError = message
            }
            .store(in: &sessionCancellables)

        session.$selectedReflectionMood
            .receive(on: RunLoop.main)
            .sink { [weak self] mood in
                self?.reflectionMood = mood
            }
            .store(in: &sessionCancellables)
    }

    private func applySessionPhase(_ phase: SessionPhase) {
        guard session?.sessionState.phase == phase else {
            return
        }
        sessionPhase = phase

        switch phase {
        case .reflecting:
            isReflectionPresented = true
            standUpFromDesk()
            if profile.onboardingStep == .enterHome || profile.onboardingStep == .sitAndFocus {
                profile.onboardingStep = .claimReward
                save()
            }
        case .idle, .completed, .abandoned:
            standUpFromDesk()
            if phase == .abandoned {
                isReflectionPresented = false
                latestSettlement = nil
            }
        case .focusing, .focusPaused, .breakRunning, .breakPaused:
            break
        }
    }

    private func sitAtDesk() {
        isSeatedAtDesk = true
        characterPosition = HomeWorld.deskSitPoint
        characterFacing = .left
        isWalking = false
        walkPhase = 0
        interaction = .sitAtDesk
    }

    private func standUpFromDesk() {
        guard isSeatedAtDesk else { return }
        isSeatedAtDesk = false
        characterPosition = HomeWorld.deskStandPoint
        characterFacing = .front
        isWalking = false
        walkPhase = 0
        interaction = HomeWorld.interaction(in: scene, at: characterPosition)
    }

    private func enterRoom() {
        move(to: .room, spawn: HomeWorld.roomSpawn)
        if profile.onboardingStep == .enterHome {
            profile.onboardingStep = .sitAndFocus
            save()
        }
        showToast("到家了")
    }

    private func exitRoom() {
        move(to: .yard, spawn: HomeWorld.yardDoorInteraction)
        showToast("院子里风很好")
    }

    private func move(to nextScene: HomeScene, spawn: WorldPoint) {
        scene = nextScene
        profile.scene = nextScene
        characterPosition = spawn
        characterFacing = nextScene == .room ? .back : .front
        isWalking = false
        walkPhase = 0
        interaction = HomeWorld.interaction(in: nextScene, at: characterPosition)
        save()
    }

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.1))
            guard !Task.isCancelled else {
                return
            }
            self?.toast = nil
        }
    }

    private static func isNight(at date: Date) -> Bool {
        let hour = Calendar.current.component(.hour, from: date)
        return hour < 6 || hour >= 19
    }

    private static func timeOfDayLabel(at date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 6..<11:
            return "清晨"
        case 11..<17:
            return "午后"
        case 17..<19:
            return "黄昏"
        default:
            return "夜晚"
        }
    }
}
