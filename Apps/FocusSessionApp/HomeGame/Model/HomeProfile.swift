import Foundation

enum HomeScene: String, Codable, CaseIterable, Sendable {
    case yard
    case room
}

enum HomeOnboardingStep: String, Codable, CaseIterable, Sendable {
    case createCharacter
    case enterHome
    case sitAndFocus
    case claimReward
    case buyFurniture
    case done
}

enum SkinTone: String, Codable, CaseIterable, Sendable {
    case porcelain
    case peach
    case honey
    case amber
    case umber
    case cocoa

    var title: String {
        switch self {
        case .porcelain: "瓷白"
        case .peach: "蜜桃"
        case .honey: "蜂蜜"
        case .amber: "琥珀"
        case .umber: "赭石"
        case .cocoa: "可可"
        }
    }
}

enum HairStyle: String, Codable, CaseIterable, Sendable {
    case bob
    case crop
    case waves
    case ponytail
    case buns
    case curls

    var title: String {
        switch self {
        case .bob: "齐耳短发"
        case .crop: "碎盖"
        case .waves: "微卷"
        case .ponytail: "马尾"
        case .buns: "双丸子"
        case .curls: "卷毛"
        }
    }
}

// MARK: - 体型

/// 身高档。
///
/// 实现方式是**整体等比缩放** `modelRoot`，不是骨骼重定向 —— 这套 VRM 没有身体
/// 形态的 blendshape（`SCNMorpher` 里只有表情），做不了真的骨骼比例调整。
/// 缩放在 ±6% 以内，是因为预览相机是正交投影（`orthographicScale` 0.85 正好
/// 框住 1.7m），再大就会切头切脚。`Character3DPreviewNSView` 会按这个系数
/// 反向调 `orthographicScale`，所以取景不会跑。
enum BodyHeight: String, Codable, CaseIterable, Sendable {
    case petite
    case standard
    case tall

    var title: String {
        switch self {
        case .petite: "娇小"
        case .standard: "标准"
        case .tall: "高挑"
        }
    }

    /// 整体缩放系数（身高方向，同时等比作用于 X/Z —— 等比才不会把人压扁）
    var scale: CGFloat {
        switch self {
        case .petite: 0.94
        case .standard: 1.0
        case .tall: 1.06
        }
    }
}

/// 体格档。只作用在横向（X/Z），纵向保持 `BodyHeight.scale`，
/// 所以「高挑 + 纤细」和「娇小 + 丰盈」是两种完全不同的人。
enum BodyBuild: String, Codable, CaseIterable, Sendable {
    case slim
    case standard
    case curvy

    var title: String {
        switch self {
        case .slim: "纤细"
        case .standard: "标准"
        case .curvy: "丰盈"
        }
    }

    /// 横向缩放系数。±6% 同样是取景与穿模的平衡点：再宽，肩线会从袖山顶出去；
    /// 再窄，手臂会陷进躯干。
    var girth: CGFloat {
        switch self {
        case .slim: 0.94
        case .standard: 1.0
        case .curvy: 1.07
        }
    }
}

// MARK: - 视觉风格

/// 描边粗细。对应逆向出来的 `_OutlineWidth`（0.075）上的一个乘数。
///
/// VRoid 素材原值就是 `.normal`（×1.0）。`.off` 用于对照，`.bold` 是「漫画感」。
enum OutlineWeight: String, Codable, CaseIterable, Sendable {
    case off
    case thin
    case normal
    case bold

    var title: String {
        switch self {
        case .off: "无描边"
        case .thin: "细"
        case .normal: "标准"
        case .bold: "粗"
        }
    }

    var multiplier: CGFloat {
        switch self {
        case .off: 0
        case .thin: 0.6
        case .normal: 1.0
        case .bold: 1.8
        }
    }
}

/// 阴影调性。作用在 MToon 的 `_ShadeShift` 上。
///
/// 逆向值：布料 -0.30 / 皮肤 -0.60。往负方向推 = 阴影更少、更亮更「柔」；
/// 往正方向推 = 阴影吃掉更多面积、对比更强更「硬」。
enum ShadeMood: String, Codable, CaseIterable, Sendable {
    case soft
    case normal
    case hard

    var title: String {
        switch self {
        case .soft: "柔和"
        case .normal: "标准"
        case .hard: "硬朗"
        }
    }

    /// 叠加到 `_ShadeShift` 上的偏移量
    var shiftDelta: Float {
        switch self {
        case .soft: -0.12
        case .normal: 0
        case .hard: 0.10
        }
    }
}

/// 预览背景。只影响更衣室/形象页的取景，不影响房间。
enum PreviewBackdrop: String, Codable, CaseIterable, Sendable {
    case light
    case warm
    case ink
    case studio

    var title: String {
        switch self {
        case .light: "浅灰"
        case .warm: "暖白"
        case .ink: "墨黑"
        case .studio: "影棚"
        }
    }
}

enum HairColor: String, Codable, CaseIterable, Sendable {
    case ink
    case chestnut
    case auburn
    case honey
    case silver
    case rose

    var title: String {
        switch self {
        case .ink: "墨黑"
        case .chestnut: "栗棕"
        case .auburn: "红棕"
        case .honey: "蜜金"
        case .silver: "银灰"
        case .rose: "玫瑰"
        }
    }
}

enum EyeStyle: String, Codable, CaseIterable, Sendable {
    case round
    case almond
    case sleepy
    case sparkle

    var title: String {
        switch self {
        case .round: "圆眼"
        case .almond: "杏眼"
        case .sleepy: "困困眼"
        case .sparkle: "亮亮眼"
        }
    }
}

enum TopStyle: String, Codable, CaseIterable, Sendable {
    case sweater
    case shirt
    case hoodie
    case pinafore
    case overalls
    case cardigan

    var title: String {
        switch self {
        case .sweater: "针织衫"
        case .shirt: "小衬衫"
        case .hoodie: "连帽卫衣"
        case .pinafore: "背带裙"
        case .overalls: "工装背带"
        case .cardigan: "开衫"
        }
    }
}

enum BottomStyle: String, Codable, CaseIterable, Sendable {
    case trousers
    case skirt
    case shorts
    case leggings

    var title: String {
        switch self {
        case .trousers: "长裤"
        case .skirt: "半身裙"
        case .shorts: "短裤"
        case .leggings: "打底裤"
        }
    }
}

enum AccessoryStyle: String, Codable, CaseIterable, Sendable {
    case none
    case beret
    case glasses
    case scarf
    case headphones
    case bow

    var title: String {
        switch self {
        case .none: "不戴"
        case .beret: "贝雷帽"
        case .glasses: "圆框眼镜"
        case .scarf: "围巾"
        case .headphones: "耳机"
        case .bow: "蝴蝶结"
        }
    }
}

struct CharacterAppearance: Codable, Equatable, Sendable {
    var skin: SkinTone
    var hairStyle: HairStyle
    var hairColor: HairColor
    var eyes: EyeStyle
    var top: TopStyle
    var bottom: BottomStyle
    var accessory: AccessoryStyle

    // MARK: - VRoid 高清细分换装部件
    var selectedTopID: String
    var selectedBottomID: String
    var selectedShoesID: String
    var selectedSocksID: String
    var selectedAccessoryID: String
    var selectedHairID: String
    var selectedHairColorHex: String
    var selectedEyeID: String
    /// 瞳色。
    ///
    /// 为什么要单独存一份颜色，而不是只存 `selectedEyeID` 让渲染器去查表：
    /// `AvatarParts.bin` 的 `__map__` 里**没有** `eye_*` 这些条目（只有头发和服装），
    /// 所以 `VRoidParts.item(forID: "eye_sapphire")` 一直返回 nil，`applyTints` 里
    /// 那行瞳色乘算从来没执行过 —— 六个瞳色选项在预览里是同一个颜色。
    /// 现在颜色直接跟着目录条目的 `accent_color` 走，和发色同一套机制。
    var selectedEyeColorHex: String

    // MARK: - 体型 / 视觉风格
    //
    // 这两组是「捏人」的另外两个维度：前面那些决定**穿什么**，这两个决定
    // **人长什么样、画面什么调子**。都带默认值，旧档解码时缺字段就是标准档。
    var bodyHeight: BodyHeight
    var bodyBuild: BodyBuild
    var outlineWeight: OutlineWeight
    var shadeMood: ShadeMood
    var backdrop: PreviewBackdrop

    /// 衣柜改版标记。
    ///
    /// 第 2 版把整套目录文案按**真实网格**重写了一遍（之前「水手服短袖衬衫」其实是
    /// 一件及踝长裙、「学院百褶短裙」其实是直筒长裤）。旧档里存的那套搭配是照着
    /// 错误描述挑出来的，留着它用户会一直看到自己没想要的那件。所以升版时把上装 /
    /// 下装一次性重置成新默认，之后用户怎么改都按原样保留。
    ///
    /// 第 3 版按单品材质重配了染色（原先那套是导出脚本用固定调色板循环刷的，
    /// 乐福鞋和百褶裙拿到同一个紫色），袜子也开始真正挂网格了，所以连袜子一起重置。
    ///
    /// 第 4 版把 VRoid 那 51 件「白模 + 一个颜色」的服装从衣柜里删掉了：这套素材
    /// 根本没有布面彩绘（`textures/*_tex.png` 全是 UV 线框模板，零件材质基色是纯白
    /// 1,1,1），穿在身上就是一块平涂色块，跟 gogh 那 318 件有真 albedo 的摆在一起
    /// 一眼就看得出是假的。现在服装全部来自 gogh，VRoid 只留头发和眼睛。
    /// 旧档里存的服装 id 全都失效了，必须重置。
    ///
    /// 后续（未升版，2026-10-27）：那 51 件**又放回来了**，因为「平涂色块」的成因
    /// 查清了 —— 不是贴图缺失（VRoid Studio 里也一样没有贴图），而是**描边没画**。
    /// 逆向出 `_OutlineColor` / `_OutlineWidth` 并接进渲染之后，褶子、领子、口袋
    /// 各自有了边线，不再是连成一片的色块（见 `MToonShading.outlineMaterial`）。
    /// 没有升版：这批 id 是新加的，旧档里存的 gogh id 依然有效，不需要重置。
    static let currentWardrobeRevision = 4
    var wardrobeRevision: Int

    init(
        skin: SkinTone = .peach,
        hairStyle: HairStyle = .bob,
        hairColor: HairColor = .chestnut,
        eyes: EyeStyle = .round,
        top: TopStyle = .sweater,
        bottom: BottomStyle = .trousers,
        accessory: AccessoryStyle = .none,
        // 默认穿搭取自 gogh 的「街头牛仔」预设：白衬衫 + 黑长裤 + 短靴。
        // VRoid 那批服装已经从衣柜删掉了（见 `currentWardrobeRevision` 第 4 版），
        // 默认值不能再指向它们，否则新用户进来是个裸模。
        selectedTopID: String = "gogh_00108",
        selectedBottomID: String = "gogh_00812",
        selectedShoesID: String = "gogh_01700",
        selectedSocksID: String = "none",
        selectedAccessoryID: String = "none",
        selectedHairID: String = "hair_twintail",
        selectedHairColorHex: String = "#3D2B1F",
        selectedEyeID: String = "eye_sapphire",
        selectedEyeColorHex: String = "#2980B9",
        bodyHeight: BodyHeight = .standard,
        bodyBuild: BodyBuild = .standard,
        outlineWeight: OutlineWeight = .normal,
        shadeMood: ShadeMood = .normal,
        backdrop: PreviewBackdrop = .light,
        wardrobeRevision: Int = CharacterAppearance.currentWardrobeRevision
    ) {
        self.skin = skin
        self.hairStyle = hairStyle
        self.hairColor = hairColor
        self.eyes = eyes
        self.top = top
        self.bottom = bottom
        self.accessory = accessory
        self.selectedTopID = selectedTopID
        self.selectedBottomID = selectedBottomID
        self.selectedShoesID = selectedShoesID
        self.selectedSocksID = selectedSocksID
        self.selectedAccessoryID = selectedAccessoryID
        self.selectedHairID = selectedHairID
        self.selectedHairColorHex = selectedHairColorHex
        self.selectedEyeID = selectedEyeID
        self.selectedEyeColorHex = selectedEyeColorHex
        self.bodyHeight = bodyHeight
        self.bodyBuild = bodyBuild
        self.outlineWeight = outlineWeight
        self.shadeMood = shadeMood
        self.backdrop = backdrop
        self.wardrobeRevision = wardrobeRevision
    }

    private enum CodingKeys: String, CodingKey {
        case skin
        case hairStyle
        case hairColor
        case eyes
        case top
        case bottom
        case accessory
        case selectedTopID
        case selectedBottomID
        case selectedShoesID
        case selectedSocksID
        case selectedAccessoryID
        case selectedHairID
        case selectedHairColorHex
        case selectedEyeID
        case selectedEyeColorHex
        case bodyHeight
        case bodyBuild
        case outlineWeight
        case shadeMood
        case backdrop
        case wardrobeRevision
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        skin = SkinTone(rawValue: try container.decodeIfPresent(String.self, forKey: .skin) ?? "") ?? .peach
        hairStyle = HairStyle(rawValue: try container.decodeIfPresent(String.self, forKey: .hairStyle) ?? "") ?? .bob
        hairColor = HairColor(rawValue: try container.decodeIfPresent(String.self, forKey: .hairColor) ?? "") ?? .chestnut
        eyes = EyeStyle(rawValue: try container.decodeIfPresent(String.self, forKey: .eyes) ?? "") ?? .round
        top = TopStyle(rawValue: try container.decodeIfPresent(String.self, forKey: .top) ?? "") ?? .sweater
        bottom = BottomStyle(rawValue: try container.decodeIfPresent(String.self, forKey: .bottom) ?? "") ?? .trousers
        accessory = AccessoryStyle(rawValue: try container.decodeIfPresent(String.self, forKey: .accessory) ?? "") ?? .none

        let storedRevision = try container.decodeIfPresent(Int.self, forKey: .wardrobeRevision) ?? 0
        let storedTop = try container.decodeIfPresent(String.self, forKey: .selectedTopID) ?? "gogh_00108"
        let storedBottom = try container.decodeIfPresent(String.self, forKey: .selectedBottomID) ?? "gogh_00812"
        if storedRevision < CharacterAppearance.currentWardrobeRevision {
            // 目录文案重写前挑的那套不算数（是照着错的描述挑的），重置成新默认。
            // 见 `currentWardrobeRevision` 的注释。
            selectedTopID = "gogh_00108"
            selectedBottomID = "gogh_00812"
            selectedSocksID = "none"
        } else {
            selectedTopID = storedTop
            selectedBottomID = storedBottom
            selectedSocksID = try container.decodeIfPresent(String.self, forKey: .selectedSocksID) ?? "none"
        }
        wardrobeRevision = CharacterAppearance.currentWardrobeRevision
        selectedShoesID = try container.decodeIfPresent(String.self, forKey: .selectedShoesID) ?? "gogh_01700"
        selectedAccessoryID = try container.decodeIfPresent(String.self, forKey: .selectedAccessoryID) ?? "none"
        selectedHairID = try container.decodeIfPresent(String.self, forKey: .selectedHairID) ?? "hair_twintail"
        selectedHairColorHex = try container.decodeIfPresent(String.self, forKey: .selectedHairColorHex) ?? "#3D2B1F"
        selectedEyeID = try container.decodeIfPresent(String.self, forKey: .selectedEyeID) ?? "eye_sapphire"
        selectedEyeColorHex = try container.decodeIfPresent(String.self, forKey: .selectedEyeColorHex) ?? "#2980B9"
        // 体型 / 视觉风格是后加的维度：旧档里没有这几个键，缺就是标准档。
        bodyHeight = BodyHeight(rawValue: try container.decodeIfPresent(String.self, forKey: .bodyHeight) ?? "") ?? .standard
        bodyBuild = BodyBuild(rawValue: try container.decodeIfPresent(String.self, forKey: .bodyBuild) ?? "") ?? .standard
        outlineWeight = OutlineWeight(rawValue: try container.decodeIfPresent(String.self, forKey: .outlineWeight) ?? "") ?? .normal
        shadeMood = ShadeMood(rawValue: try container.decodeIfPresent(String.self, forKey: .shadeMood) ?? "") ?? .normal
        backdrop = PreviewBackdrop(rawValue: try container.decodeIfPresent(String.self, forKey: .backdrop) ?? "") ?? .light
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(skin.rawValue, forKey: .skin)
        try container.encode(hairStyle.rawValue, forKey: .hairStyle)
        try container.encode(hairColor.rawValue, forKey: .hairColor)
        try container.encode(eyes.rawValue, forKey: .eyes)
        try container.encode(top.rawValue, forKey: .top)
        try container.encode(bottom.rawValue, forKey: .bottom)
        try container.encode(accessory.rawValue, forKey: .accessory)
        try container.encode(selectedTopID, forKey: .selectedTopID)
        try container.encode(selectedBottomID, forKey: .selectedBottomID)
        try container.encode(selectedShoesID, forKey: .selectedShoesID)
        try container.encode(selectedSocksID, forKey: .selectedSocksID)
        try container.encode(selectedAccessoryID, forKey: .selectedAccessoryID)
        try container.encode(selectedHairID, forKey: .selectedHairID)
        try container.encode(selectedHairColorHex, forKey: .selectedHairColorHex)
        try container.encode(selectedEyeID, forKey: .selectedEyeID)
        try container.encode(selectedEyeColorHex, forKey: .selectedEyeColorHex)
        try container.encode(bodyHeight.rawValue, forKey: .bodyHeight)
        try container.encode(bodyBuild.rawValue, forKey: .bodyBuild)
        try container.encode(outlineWeight.rawValue, forKey: .outlineWeight)
        try container.encode(shadeMood.rawValue, forKey: .shadeMood)
        try container.encode(backdrop.rawValue, forKey: .backdrop)
        try container.encode(wardrobeRevision, forKey: .wardrobeRevision)
    }
}

struct PlacedFurniture: Codable, Equatable, Sendable {
    var slot: FurnitureSlot
    var itemID: String
}

struct HomeReward: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let coins: Int
    let focusedMinutes: Int
    let intention: String
    let earnedAt: Date
}

struct HomeProfile: Codable, Equatable, Sendable {
    var schemaVersion: Int
    var hasCreatedCharacter: Bool
    var appearance: CharacterAppearance
    var coins: Int
    var lifetimeFocusMinutes: Int
    var ownedFurnitureIDs: Set<String>
    var placedFurniture: [PlacedFurniture]
    /// 自由摆放的房间布局（schemaVersion 2 起）。
    ///
    /// `placedFurniture` 是 v1 的槽位模型，现在只作为 **2D 像素渲染器** 和旧代码的兼容视图，
    /// 由 `syncLegacySlots()` 从 `roomLayout` 派生。真正的数据源是 `roomLayout`。
    var roomLayout: RoomLayout
    var scene: HomeScene
    var pendingRewards: [HomeReward]
    var claimedRewardIDs: Set<UUID>
    var onboardingStep: HomeOnboardingStep
    var lastSeenAt: Date

    init(
        schemaVersion: Int = 6,
        hasCreatedCharacter: Bool = false,
        appearance: CharacterAppearance = CharacterAppearance(),
        coins: Int = 0,
        lifetimeFocusMinutes: Int = 0,
        ownedFurnitureIDs: Set<String> = HomeCatalog.startingItemIDs,
        placedFurniture: [PlacedFurniture] = HomeCatalog.startingPlacements,
        roomLayout: RoomLayout = RoomCatalog.starterLayout(),
        scene: HomeScene = .yard,
        pendingRewards: [HomeReward] = [],
        claimedRewardIDs: Set<UUID> = [],
        onboardingStep: HomeOnboardingStep = .createCharacter,
        lastSeenAt: Date = Date()
    ) {
        self.schemaVersion = schemaVersion
        self.hasCreatedCharacter = hasCreatedCharacter
        self.appearance = appearance
        self.coins = coins
        self.lifetimeFocusMinutes = lifetimeFocusMinutes
        self.ownedFurnitureIDs = ownedFurnitureIDs
        self.placedFurniture = placedFurniture
        self.roomLayout = roomLayout
        self.scene = scene
        self.pendingRewards = pendingRewards
        self.claimedRewardIDs = claimedRewardIDs
        self.onboardingStep = onboardingStep
        self.lastSeenAt = lastSeenAt
    }

    static func fresh(now: Date = Date()) -> HomeProfile {
        HomeProfile(lastSeenAt: now)
    }

    var pendingCoins: Int {
        pendingRewards.reduce(0) { $0 + $1.coins }
    }

    func placedItemID(for slot: FurnitureSlot) -> String? {
        placedFurniture.first(where: { $0.slot == slot })?.itemID
    }

    func placedItem(for slot: FurnitureSlot) -> FurnitureItem? {
        guard let itemID = placedItemID(for: slot) else {
            return nil
        }
        return HomeCatalog.item(id: itemID)
    }

    func owns(_ item: FurnitureItem) -> Bool {
        ownedFurnitureIDs.contains(item.id)
    }

    /// 把自由摆放布局投影回 v1 的槽位视图。
    ///
    /// `placedFurniture` 现在只剩两个用途：经济系统（已购/装备判定）和旧档解码。
    /// 房间的空间判断、碰撞、绘制全部读 `roomLayout`。
    /// 这里保留投影是为了老存档还能被正确读出来，不是因为画面还依赖它。
    mutating func syncLegacySlots() {
        var bySlot: [FurnitureSlot: String] = [:]
        for placement in roomLayout.placements {
            guard let item = HomeCatalog.item(id: placement.itemID) else { continue }
            if bySlot[item.slot] == nil {
                bySlot[item.slot] = item.id
            }
        }
        // 书桌是固定件，槽位视图里永远保留当前款式。
        if let deskID = placedItemID(for: .desk) {
            bySlot[.desk] = deskID
        }
        placedFurniture = FurnitureSlot.shopOrder.compactMap { slot in
            guard let id = bySlot[slot] else { return nil }
            return PlacedFurniture(slot: slot, itemID: id)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case hasCreatedCharacter
        case appearance
        case coins
        case lifetimeFocusMinutes
        case ownedFurnitureIDs
        case placedFurniture
        case roomLayout
        case scene
        case pendingRewards
        case claimedRewardIDs
        case onboardingStep
        case lastSeenAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        hasCreatedCharacter = try container.decodeIfPresent(Bool.self, forKey: .hasCreatedCharacter) ?? false
        appearance = try container.decodeIfPresent(CharacterAppearance.self, forKey: .appearance) ?? CharacterAppearance()
        coins = try container.decodeIfPresent(Int.self, forKey: .coins) ?? 0
        lifetimeFocusMinutes = try container.decodeIfPresent(Int.self, forKey: .lifetimeFocusMinutes) ?? 0
        ownedFurnitureIDs = Set(try container.decodeIfPresent([String].self, forKey: .ownedFurnitureIDs) ?? [])
        placedFurniture = try container.decodeIfPresent([PlacedFurniture].self, forKey: .placedFurniture) ?? []
        // v1 存档没有 roomLayout：从槽位摆位迁移，别让老玩家的家具凭空消失。
        if let layout = try container.decodeIfPresent(RoomLayout.self, forKey: .roomLayout) {
            roomLayout = layout
        } else {
            roomLayout = RoomMigration.layout(from: placedFurniture)
        }
        // v3：房间自带的那 14 件装饰（衣柜、冰箱、空调、海报……）从"场景里写死的节点"
        // 变成了摆放系统里的普通家具。老存档的 roomLayout 里没有它们，补一次。
        //
        // 用 `schemaVersion` 当闸门，而不是每次加载都补 —— 补两次的后果是
        // 玩家主动删掉的衣柜下次启动自己长回来，那比不能删还难受。
        if schemaVersion < 3 {
            roomLayout = RoomFixture.addingMissing(to: roomLayout)
            schemaVersion = 4
        } else if schemaVersion < 4 {
            roomLayout = RoomFixture.addingMissing(to: roomLayout, specs: RoomFixture.v4AddedSpecs)
            schemaVersion = 4
        }
        // v5：把家具位置按设计坐标回正一次。
        //
        // 之前每加一批新家具，`fittedToCurrentRoom()` 都会把"和别的东西挤在一起"的
        // 那几件重新找地方 —— 结果是书桌被挪到房间中间、显示器和键盘留在原地悬空，
        // 玩家每次更新都得自己一件件拖回去。现在读档不再挪家具（见 `fittedToCurrentRoom`），
        // 但已经散掉的存档得回正一次，否则他们看到的还是那间乱屋子。
        //
        // v6：修正了三件挂墙件的位置（空调压在窗框上、六边形灯板贴在玻璃上、
        // 串灯和软木板在窗洞里互相穿）。这些是 `RoomFixture` 里的设计坐标，
        // 已经回正过的存档不会自己重读，所以再触发一次。
        //
        // **以后再调 `RoomFixture` 的坐标不要跟着升版本号。** 玩家摆过的位置是他们自己的，
        // 每升一次就把整间屋子抹掉一次，正是这次要解决的问题。新增家具靠
        // `addingMissing` 落到设计坐标上就够了，不需要动老的。
        if schemaVersion < 6 {
            roomLayout = RoomCatalog.tidyLayout(preserving: roomLayout)
            schemaVersion = 6
        }
        for p in roomLayout.placements where p.itemID == "fixture.cat" {
            roomLayout.remove(id: p.id)
        }
        scene = HomeScene(rawValue: try container.decodeIfPresent(String.self, forKey: .scene) ?? "") ?? .yard
        pendingRewards = try container.decodeIfPresent([HomeReward].self, forKey: .pendingRewards) ?? []
        claimedRewardIDs = Set(try container.decodeIfPresent([UUID].self, forKey: .claimedRewardIDs) ?? [])
        onboardingStep = HomeOnboardingStep(rawValue: try container.decodeIfPresent(String.self, forKey: .onboardingStep) ?? "") ?? .createCharacter
        lastSeenAt = try container.decodeIfPresent(Date.self, forKey: .lastSeenAt) ?? Date()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(hasCreatedCharacter, forKey: .hasCreatedCharacter)
        try container.encode(appearance, forKey: .appearance)
        try container.encode(coins, forKey: .coins)
        try container.encode(lifetimeFocusMinutes, forKey: .lifetimeFocusMinutes)
        try container.encode(ownedFurnitureIDs.sorted(), forKey: .ownedFurnitureIDs)
        try container.encode(placedFurniture, forKey: .placedFurniture)
        try container.encode(roomLayout, forKey: .roomLayout)
        try container.encode(scene.rawValue, forKey: .scene)
        try container.encode(pendingRewards, forKey: .pendingRewards)
        try container.encode(Array(claimedRewardIDs), forKey: .claimedRewardIDs)
        try container.encode(onboardingStep.rawValue, forKey: .onboardingStep)
        try container.encode(lastSeenAt, forKey: .lastSeenAt)
    }
}
