import Foundation

// MARK: - 房间坐标与尺度
//
// 小屋的坐标系和 `HomeSceneKitView` 的 3D 房间完全一致：
//   x ∈ [0, width]   向右
//   z ∈ [0, depth]   向里（后墙在 z = 0，左墙在 x = 0）
//   y                高度
//
// 之所以不做一套独立的"玩法坐标"再换算，是因为换算层是 bug 的温床：
// 只要 3D 房间和玩法数据共用一套数，家具落点、碰撞框、存档三者永远不会漂移。
//
// 尺度依据：家具尺寸是从本机 MDS 模型的网格顶点实测出来的（世界单位 = 米），
// 双人床长 1.81、单人床 2.13、书桌深 0.68。原来房间 9 × 8（72 m²）时，
// 一张 1.81 米的床只占进深的 23%，看上去就是"屋子大、家具小"。
// 现在收到 6.6 × 5.2（34 m²），床占进深 35%，和真实卧室的比例接近。
enum RoomMetrics {
    static let width: Double = 6.6
    static let depth: Double = 5.2
    static let height: Double = 3.1

    /// 家具离墙 / 离地的最小间距，避免模型穿进踢脚线。
    static let wallInset: Double = 0.14
    /// 地面可摆放范围的内缩量。
    static let floorMargin: Double = 0.10
    /// 墙面挂件的可挂高度范围。
    static let wallMinElevation: Double = 0.55
    static let wallMaxElevation: Double = 2.55
}

// MARK: - 物品分类

/// 物品靠什么支撑。
///
/// 三种挂载方式不是拍脑袋分的，是从原版模型的几何直接判定出来的：
/// - `floor`：包围盒 `minY ≈ 0`，XZ 居中，pivot 在地面；
/// - `wall`：`minX ≈ 0` 且朝 +X 伸展，pivot 在墙面；
/// - `ceiling`：`maxY ≈ 0` 且朝 -Y 下垂，pivot 在天花板。
/// 早期版本把 28 件吊顶灯当成挂墙件，结果它们全被钉在墙上。
enum RoomSurfaceKind: String, Codable, Sendable, CaseIterable {
    case floor
    case wall
    case ceiling
}

/// 可挂的两面墙。后墙朝 +z，左墙朝 +x，旋转角由墙决定，玩家不用自己转。
enum RoomWallSide: String, Codable, Sendable, CaseIterable {
    case back
    case left

    /// 物品贴在这面墙上时的朝向（度）。
    var facingDegrees: Double {
        switch self {
        case .back: 0
        case .left: 90
        }
    }

    var title: String {
        switch self {
        case .back: "后墙"
        case .left: "左墙"
        }
    }
}

/// 小屋原生那 22 件家具的手调美术。
///
/// 这些是**手写**的建模函数（`RoomItemArt`），因为初始房间那几件要经得起细看 ——
/// 床、书架、地毯是玩家每天都会盯着的东西，程序化参数化反而不如手调。
/// 从 MDS 复刻来的 2018 件走 `RoomItemFamily` 的参数化建模器，
/// 这里留 `nil` 表示"没有专门手调过"。
enum RoomItemKind: String, Codable, Sendable, CaseIterable {
    case bed
    case bookshelf
    case rug
    case plant
    case lamp
    case wallArt
    case wallShelf
    case windowSeat
    case hearthPot
    case wallClock
    case desk

    /// 手调美术也归到参数化族里 —— 家具库按族分栏时，
    /// 手调的床和复刻的床应该并排出现，而不是分成两个抽屉。
    var family: RoomItemFamily {
        switch self {
        case .bed: .bed
        case .bookshelf: .shelving
        case .rug: .textile
        case .plant: .flora
        case .lamp: .light
        case .wallArt, .wallClock: .wallDecor
        case .wallShelf: .shelving
        case .windowSeat: .seating
        case .hearthPot: .prop
        case .desk: .table
        }
    }
}

// MARK: - 物品定义

/// 家具的**静态**属性。和 MDS 的 `PlaceableObjectsData` 对应：
/// 尺寸、可放表面、能否镜像、能否染色、吸附步进。
struct RoomItemDefinition: Identifiable, Sendable, Equatable {
    let id: String
    /// 手调美术。为 `nil` 时走 `family` 的参数化建模。
    let kind: RoomItemKind?
    /// 美术原型族。决定"长什么样"，也是家具库的分类维度。
    let family: RoomItemFamily
    let surface: RoomSurfaceKind
    /// 宽（x）、高（y）、深（z），单位是房间坐标的"米"。
    let width: Double
    let height: Double
    let depth: Double
    let collidable: Bool
    let mirrorable: Bool
    let colorable: Bool
    /// 别的家具能不能摞在它**上面**。
    ///
    /// 判据是「有没有一个够厚实的顶面」，不是「能不能碰」：
    /// 地毯只有 2 厘米，花瓶摞上去等于没摞；吊顶件和挂墙件的"顶"是墙和天花板，
    /// 更不该承托。所以默认按 `surface == .floor && height >= 0.10` 推导，
    /// 需要特例时再显式传值。
    let stackable: Bool
    /// 旋转吸附步进（度）。MDS 实测是 45°。
    let snapDegrees: Double
    /// 挂墙物品默认落在哪面墙。
    let defaultWall: RoomWallSide?
    /// 程序化建模的随机种子。同一个 seed 永远得到同一套配色和细节，
    /// 所以同一件家具两次摆进来长得一样，不同家具之间又不会撞脸。
    let seed: UInt32

    init(
        id: String,
        kind: RoomItemKind? = nil,
        family: RoomItemFamily = .prop,
        surface: RoomSurfaceKind = .floor,
        width: Double,
        height: Double,
        depth: Double,
        collidable: Bool = true,
        mirrorable: Bool = false,
        colorable: Bool = false,
        snapDegrees: Double = 45,
        defaultWall: RoomWallSide? = nil,
        stackable: Bool? = nil,
        seed: UInt32 = 0
    ) {
        self.id = id
        self.kind = kind
        // 有手调美术的一律按手调美术所属的族归类：手调的床就是床，
        // 不会因为调用点忘了写 `family` 而掉进"摆件"里。
        self.family = kind?.family ?? family
        self.surface = surface
        self.width = width
        self.height = height
        self.depth = depth
        self.collidable = collidable
        self.mirrorable = mirrorable
        self.colorable = colorable
        self.snapDegrees = snapDegrees
        self.defaultWall = defaultWall
        self.stackable = stackable ?? (surface == .floor && height >= 0.10)
        self.seed = seed
    }
}

// MARK: - 摆放实例

/// 一件被摆进房间的家具。只存**变换和外观**，尺寸永远从定义里查 ——
/// 这样调平衡（改尺寸）不需要迁移存档。
struct RoomPlacement: Identifiable, Equatable, Sendable {
    var id: UUID
    var itemID: String
    var x: Double
    var z: Double
    /// 绕 Y 轴旋转，单位度。
    var rotation: Double
    /// 整体缩放。1.0 是原始尺寸。
    var scale: Double
    /// 离地高度。落地物品恒为 0，挂墙物品是挂高。
    var elevation: Double
    /// 染色后的十六进制颜色；nil 表示用原色。
    var colorHex: String?
    var mirrored: Bool

    init(
        id: UUID = UUID(),
        itemID: String,
        x: Double,
        z: Double,
        rotation: Double = 0,
        scale: Double = 1,
        elevation: Double = 0,
        colorHex: String? = nil,
        mirrored: Bool = false
    ) {
        self.id = id
        self.itemID = itemID
        self.x = x
        self.z = z
        self.rotation = rotation
        self.scale = scale
        self.elevation = elevation
        self.colorHex = colorHex
        self.mirrored = mirrored
    }
}

// MARK: - 占地框

/// 旋转后的轴对齐包围盒。家具只绕 Y 轴转，所以 AABB 足够做碰撞，
/// 不需要 OBB 那套分离轴 —— 小屋里的家具全是方盒子。
struct RoomFootprintBox: Equatable, Sendable {
    var minX: Double
    var maxX: Double
    var minZ: Double
    var maxZ: Double

    var width: Double { maxX - minX }
    var depth: Double { maxZ - minZ }
    var centerX: Double { (minX + maxX) / 2 }
    var centerZ: Double { (minZ + maxZ) / 2 }

    func intersects(_ other: RoomFootprintBox, tolerance: Double = 0.02) -> Bool {
        let overlapX = min(maxX, other.maxX) - max(minX, other.minX)
        let overlapZ = min(maxZ, other.maxZ) - max(minZ, other.minZ)
        return overlapX > tolerance && overlapZ > tolerance
    }

    func insetBy(_ amount: Double) -> RoomFootprintBox {
        RoomFootprintBox(
            minX: minX + amount,
            maxX: maxX - amount,
            minZ: minZ + amount,
            maxZ: maxZ - amount
        )
    }
}

extension RoomPlacement {
    /// 占地框（含缩放与旋转）。
    func footprint(definition: RoomItemDefinition) -> RoomFootprintBox {
        let isGuitar = itemID.contains("guitar")
        let isFlat = isGuitar && elevation > 0.05
        let w = (isFlat ? 0.95 : definition.width) * scale
        let d = (isFlat ? 0.38 : definition.depth) * scale
        let radians = rotation * .pi / 180
        let cosA = abs(cos(radians))
        let sinA = abs(sin(radians))
        let halfW = (w * cosA + d * sinA) / 2
        let halfD = (w * sinA + d * cosA) / 2
        return RoomFootprintBox(
            minX: x - halfW,
            maxX: x + halfW,
            minZ: z - halfD,
            maxZ: z + halfD
        )
    }
}

// MARK: - 立体占位

/// 家具在房间里的**立体**占位盒子。
///
/// 原来只有二维占地框，于是「花瓶放进柜子里」和「花瓶放在柜子上」在数据上
/// 是同一件事 —— 都被判成重叠。要支持摞放，就必须把高度也算进来：
/// 两件家具只有在**三个轴**上都相交时才算挤在一起，上下贴着不算。
///
/// `minY` 的基准随挂载方式不同，这是历史原因，不是随意定的：
/// - 落地件 pivot 在底面，`elevation` 就是离地高度；
/// - 挂墙件 pivot 在板子中心，`elevation` 是挂高（中心线）；
/// - 吊顶件 pivot 在天花板，模型朝下长。
struct RoomVolume: Equatable, Sendable {
    var footprint: RoomFootprintBox
    var minY: Double
    var maxY: Double

    var height: Double { maxY - minY }

    /// 三轴都相交才算碰撞。`tolerance` 让"正好贴在一起"不算相交 ——
    /// 花瓶底面落在柜子顶面上，两者 y 区间端点是同一个数。
    func intersects(_ other: RoomVolume, tolerance: Double = 0.02) -> Bool {
        guard footprint.intersects(other.footprint, tolerance: tolerance) else { return false }
        let overlapY = Swift.min(maxY, other.maxY) - Swift.max(minY, other.minY)
        return overlapY > tolerance
    }
}

extension RoomPlacement {
    /// 立体占位（含缩放与旋转）。
    func volume(definition: RoomItemDefinition) -> RoomVolume {
        let isGuitar = itemID.contains("guitar")
        let isFlat = isGuitar && elevation > 0.05
        let box = footprint(definition: definition)
        let tall = (isFlat ? 0.16 : definition.height) * scale
        switch definition.surface {
        case .floor:
            return RoomVolume(footprint: box, minY: elevation, maxY: elevation + tall)
        case .wall:
            return RoomVolume(
                footprint: box,
                minY: elevation - tall / 2,
                maxY: elevation + tall / 2
            )
        case .ceiling:
            return RoomVolume(
                footprint: box,
                minY: elevation - tall,
                maxY: elevation
            )
        }
    }
}

// MARK: - 房间布局

/// 房间里所有可移动家具的集合。
///
/// 存盘走**列式**（和 MDS 的 `FurnitureSave` 同构）：12 件家具存成 12 个平行数组，
/// 比 12 个字典对象小得多，而且读档时能按索引一件一件地实例化，不会卡帧。
struct RoomLayout: Equatable, Sendable {
    private(set) var placements: [RoomPlacement]

    init(placements: [RoomPlacement] = []) {
        self.placements = placements
    }

    var isEmpty: Bool { placements.isEmpty }

    func placement(id: UUID) -> RoomPlacement? {
        placements.first { $0.id == id }
    }

    func index(of id: UUID) -> Int? {
        placements.firstIndex { $0.id == id }
    }

    func first(itemID: String) -> RoomPlacement? {
        placements.first { $0.itemID == itemID }
    }

    func all(itemID: String) -> [RoomPlacement] {
        placements.filter { $0.itemID == itemID }
    }

    mutating func insert(_ placement: RoomPlacement) {
        placements.append(placement)
    }

    mutating func remove(id: UUID) {
        placements.removeAll { $0.id == id }
    }

    mutating func replace(_ placement: RoomPlacement) {
        guard let index = index(of: placement.id) else { return }
        placements[index] = placement
    }

    /// 把某个物品的所有实例换掉（买新款式时用）。
    mutating func replaceItem(itemID: String, with newItemID: String) {
        for index in placements.indices where placements[index].itemID == itemID {
            placements[index].itemID = newItemID
        }
    }
}

// MARK: - 列式编解码

extension RoomLayout: Codable {
    private enum CodingKeys: String, CodingKey {
        case ids, itemIDs, xs, zs, rotations, scales, elevations, colors, mirrors
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let ids = try container.decodeIfPresent([UUID].self, forKey: .ids) ?? []
        let itemIDs = try container.decodeIfPresent([String].self, forKey: .itemIDs) ?? []
        let xs = try container.decodeIfPresent([Double].self, forKey: .xs) ?? []
        let zs = try container.decodeIfPresent([Double].self, forKey: .zs) ?? []
        let rotations = try container.decodeIfPresent([Double].self, forKey: .rotations) ?? []
        let scales = try container.decodeIfPresent([Double].self, forKey: .scales) ?? []
        let elevations = try container.decodeIfPresent([Double].self, forKey: .elevations) ?? []
        let colors = try container.decodeIfPresent([String?].self, forKey: .colors) ?? []
        let mirrors = try container.decodeIfPresent([Bool].self, forKey: .mirrors) ?? []

        // 列长度不一致说明存档被截断过，按最短的一列收口，宁可少几件也不崩。
        let count = min(
            ids.count, itemIDs.count, xs.count, zs.count,
            rotations.count, scales.count, elevations.count
        )
        var restored: [RoomPlacement] = []
        restored.reserveCapacity(count)
        for index in 0..<count {
            restored.append(
                RoomPlacement(
                    id: ids[index],
                    itemID: itemIDs[index],
                    x: xs[index],
                    z: zs[index],
                    rotation: rotations[index],
                    scale: scales[index],
                    elevation: elevations[index],
                    colorHex: index < colors.count ? colors[index] : nil,
                    mirrored: index < mirrors.count ? mirrors[index] : false
                )
            )
        }
        placements = restored
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(placements.map(\.id), forKey: .ids)
        try container.encode(placements.map(\.itemID), forKey: .itemIDs)
        try container.encode(placements.map(\.x), forKey: .xs)
        try container.encode(placements.map(\.z), forKey: .zs)
        try container.encode(placements.map(\.rotation), forKey: .rotations)
        try container.encode(placements.map(\.scale), forKey: .scales)
        try container.encode(placements.map(\.elevation), forKey: .elevations)
        try container.encode(placements.map(\.colorHex), forKey: .colors)
        try container.encode(placements.map(\.mirrored), forKey: .mirrors)
    }
}
