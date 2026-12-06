import Foundation

/// 房间自带的那批手工装饰 —— 衣柜、冰箱、吉他、落地镜、海报……
///
/// 它们的美术不是 `RoomItemArt` 那套程序化模型，而是 `HomeSceneKitView` 里
/// 一段段手写的 SceneKit 代码：衣柜的木纹、冰箱门上的贴纸、吉他斜靠的角度，
/// 都是逐件调过的。所以这批件**不走**程序化建模 —— 渲染层照旧用自己的
/// 构建函数生成节点，只是把节点装进一个由 `RoomPlacement` 驱动的容器。
/// 外观一行没改，但从此能选中、拖动、旋转、删除、撤销。
///
/// 以前它们是直接 `addChildNode` 到场景根节点的，不在 `RoomLayout` 里，
/// 于是玩家在装修模式下点哪个都没反应 —— 房间里看着满满当当，能动的只有
/// 床、书架、圆毯三件。这个文件就是为了把这批装饰收进摆放系统。
///
/// **`id` 必须写死**：存档里记的就是它。随机生成会导致每次启动都多出一套，
/// 或者玩家删掉之后又冒回来。
enum RoomFixture {

    /// 一件装饰的静态描述。尺寸是按各构建函数里的几何参数量的，
    /// 精度到厘米 —— 它们不参与碰撞（`collidable = false`），
    /// 尺寸只用来画选中环、算贴墙边界、在托盘里显示。
    struct Spec: Sendable {
        let id: UUID
        let itemID: String
        let name: String
        let family: RoomItemFamily
        let surface: RoomSurfaceKind
        let width: Double
        let height: Double
        let depth: Double
        /// 初始落点的世界坐标。落地件 `elevation = 0`，
        /// 挂墙件是板面中心的离地高度。
        let x: Double
        let z: Double
        let elevation: Double
        let defaultWall: RoomWallSide?
        let stackable: Bool
        let collidable: Bool

        init(
            id: UUID,
            itemID: String,
            name: String,
            family: RoomItemFamily,
            surface: RoomSurfaceKind,
            width: Double,
            height: Double,
            depth: Double,
            x: Double,
            z: Double,
            elevation: Double,
            defaultWall: RoomWallSide? = nil,
            stackable: Bool = false,
            collidable: Bool = true
        ) {
            self.id = id
            self.itemID = itemID
            self.name = name
            self.family = family
            self.surface = surface
            self.width = width
            self.height = height
            self.depth = depth
            self.x = x
            self.z = z
            self.elevation = elevation
            self.defaultWall = defaultWall
            self.stackable = stackable
            self.collidable = collidable
        }

        var definition: RoomItemDefinition {
            RoomItemDefinition(
                id: itemID,
                family: family,
                surface: surface,
                width: width,
                height: height,
                depth: depth,
                collidable: collidable,
                mirrorable: false,
                colorable: false,
                snapDegrees: surface == .wall ? 0 : 45,
                defaultWall: defaultWall,
                stackable: stackable
            )
        }

        /// 初始朝向（度）。挂墙件由墙决定，落地件是 0。
        ///
        /// 这个值不只是存档里的初值 —— `adopt` 还要用它把手工模型的朝向
        /// 「归零」到摆放系统的约定上：手写代码里的海报自己转了 90°，
        /// 容器再转 90° 就成了 180°（正面朝墙里）。详见 `HomeSceneKitView.adopt`。
        var defaultRotation: Double {
            if itemID == "fixture.guitar" && elevation > 0.05 {
                return 90
            }
            return surface == .wall ? (defaultWall ?? .back).facingDegrees : 0
        }

        func placement() -> RoomPlacement {
            RoomPlacement(
                id: id,
                itemID: itemID,
                x: x,
                z: z,
                rotation: defaultRotation,
                scale: 1,
                elevation: elevation
            )
        }
    }

    // MARK: - 清单
    //
    // 顺序就是初始房间的摆放顺序，和 `HomeSceneKitView.buildDecoratedInterior`
    // 里的调用顺序一致 —— 两边对不上时最容易发现。

    /// 衣柜 + 顶上的两个快递箱。柜顶 2.50，箱子压扁过：
    /// 原来两个箱子叠到 3.33 米，比 3.1 米的层高还高，直接穿进天花板。
    static let wardrobe = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000001"),
        itemID: "fixture.wardrobe",
        name: "衣柜",
        family: .casework,
        surface: .floor,
        width: 1.10, height: 3.05, depth: 0.75,
        // 柜背贴左墙。原来写 0.60 / 0.425（柜背在 0.05，正好压住踢脚线），
        // 差几厘米就落在 `floorMargin` 外面 —— 摆位规则会认为初始布局本身非法。
        // 挪到 0.65 / 0.475 让柜背落在 0.10，肉眼看不出来，规则上却自洽了。
        x: 0.65, z: 0.475, elevation: 0,
        defaultWall: nil,
        stackable: false
    )

    /// 后墙上的壁挂空调。
    ///
    /// 位置换过两次，都是为了躲开那扇窗：窗洞在**后墙** x 1.8–4.6、y 1.05–2.75，
    /// 而后墙左段被 3.05 米高的衣柜占掉（x 0.10–1.20），右段留给串灯和软木板，
    /// 窗洞上方只剩 0.35 米，比机器本身还矮。所以空调挂**左墙**，
    /// 高度 2.80 米 —— 正好在 2.40 米高的书柜上方，也不会挡到海报。
    static let airConditioner = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000002"),
        itemID: "fixture.ac",
        name: "壁挂空调",
        family: .appliance,
        surface: .wall,
        width: 1.15, height: 0.36, depth: 0.24,
        x: 0.14, z: 1.72, elevation: 2.80,
        defaultWall: .left,
        stackable: false
    )

    /// 床头柜 + 台灯 + 手机。
    static let nightstand = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000003"),
        itemID: "fixture.nightstand",
        name: "床头柜",
        family: .casework,
        surface: .floor,
        width: 0.45, height: 0.71, depth: 0.45,
        x: 4.15, z: 0.375, elevation: 0,
        defaultWall: nil,
        stackable: true
    )

    /// 床头上方的串灯。8 颗灯泡沿后墙铺开 1.75 米。
    ///
    /// 挂高从 1.95 降到 1.45：后墙窗洞占掉 x 1.8–4.6、y 1.05–2.75，
    /// 右边那截实体墙只有 2 米宽，串灯（1.8 米）几乎占满，
    /// 软木板只能往上摞 —— 串灯压到 1.45，两层才不打架。
    static let fairyLights = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000004"),
        itemID: "fixture.fairylights",
        name: "串灯",
        family: .light,
        surface: .wall,
        width: 1.80, height: 0.29, depth: 0.05,
        x: 5.475, z: 0.14, elevation: 1.45,
        defaultWall: .back,
        stackable: false,
        collidable: false
    )

    /// 软木板。同样躲开窗洞，贴在串灯上方。
    static let corkboard = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000005"),
        itemID: "fixture.corkboard",
        name: "软木板",
        family: .wallDecor,
        surface: .wall,
        width: 1.10, height: 0.85, depth: 0.02,
        x: 5.20, z: 0.02, elevation: 2.15,
        defaultWall: .back,
        stackable: false
    )

    /// 斜靠左墙或横放书柜顶的木吉他。
    static let guitar = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000006"),
        itemID: "fixture.guitar",
        name: "木吉他",
        family: .instrument,
        surface: .floor,
        width: 0.34, height: 1.12, depth: 0.38,
        x: 0.42, z: 1.72, elevation: 2.40,
        defaultWall: nil,
        stackable: false,
        collidable: true
    )

    /// 小冰箱 + 顶上的电水壶和泡面。
    static let miniFridge = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000007"),
        itemID: "fixture.fridge",
        name: "小冰箱",
        family: .appliance,
        surface: .floor,
        width: 0.55, height: 1.15, depth: 0.65,
        x: 0.375, z: 2.95, elevation: 0,
        defaultWall: nil,
        stackable: true
    )

    /// 落地镜。**宽深是反的**：镜面朝 +x（贴着左墙），所以薄的那一轴是 X。
    /// 写成 0.55 × 0.14 会让占地框横过来，一半插进墙里（初始位置直接出界）。
    static let mirror = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000008"),
        itemID: "fixture.mirror",
        name: "落地镜",
        family: .prop,
        surface: .floor,
        width: 0.14, height: 1.70, depth: 0.55,
        x: 0.24, z: 3.75, elevation: 0,
        defaultWall: nil,
        stackable: false
    )

    /// 三层鞋架。
    static let shoeRack = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000009"),
        itemID: "fixture.shoerack",
        name: "鞋架",
        family: .storage,
        surface: .floor,
        width: 0.36, height: 0.50, depth: 0.80,
        x: 0.28, z: 4.50, elevation: 0,
        defaultWall: nil,
        stackable: true
    )

    /// 脏衣篮。
    static let hamper = Spec(
        id: uuid("A1000000-0000-4000-8000-00000000000A"),
        itemID: "fixture.hamper",
        name: "脏衣篮",
        family: .storage,
        surface: .floor,
        width: 0.48, height: 0.65, depth: 0.48,
        x: 0.80, z: 4.72, elevation: 0,
        defaultWall: nil,
        stackable: false
    )

    /// 门口地垫。
    static let doormat = Spec(
        id: uuid("A1000000-0000-4000-8000-00000000000B"),
        itemID: "fixture.doormat",
        name: "门口地垫",
        family: .textile,
        surface: .floor,
        width: 0.65, height: 0.02, depth: 0.95,
        x: 1.55, z: 4.625, elevation: 0,
        defaultWall: nil,
        stackable: false,
        collidable: false
    )

    /// 左墙的挂衣钩 + 卫衣。
    ///
    /// 位置往门口挪到 4.80、宽度收到 0.60：海报占的是 z 3.40–4.50，
    /// 原来钩子从 4.275 起，横杆会横穿海报左下角 —— 同一面墙上两件东西
    /// 真叠在一起，看起来像渲染错位。现在正好接在海报后面。
    static let coatRack = Spec(
        id: uuid("A1000000-0000-4000-8000-00000000000C"),
        itemID: "fixture.coatrack",
        name: "挂衣钩",
        family: .storage,
        surface: .wall,
        width: 0.60, height: 0.80, depth: 0.14,
        x: 0.14, z: 4.80, elevation: 1.90,
        defaultWall: .left,
        stackable: false
    )

    /// 左墙的海报。
    static let poster = Spec(
        id: uuid("A1000000-0000-4000-8000-00000000000D"),
        itemID: "fixture.poster",
        name: "海报",
        family: .wallDecor,
        surface: .wall,
        width: 1.10, height: 1.55, depth: 0.02,
        x: 0.02, z: 3.95, elevation: 2.00,
        defaultWall: .left,
        stackable: false
    )

    /// 懒人沙发。
    static let beanbag = Spec(
        id: uuid("A1000000-0000-4000-8000-00000000000E"),
        itemID: "fixture.beanbag",
        name: "懒人沙发",
        family: .seating,
        surface: .floor,
        width: 0.99, height: 0.50, depth: 0.99,
        x: 3.50, z: 3.50, elevation: 0,
        defaultWall: nil,
        stackable: false
    )

    /// 电动升降桌（独立可收起、可移动，桌面上可承托显示器、主机、键鼠等配件）。
    static let desk = Spec(
        id: uuid("A1000000-0000-4000-8000-00000000000F"),
        itemID: "fixture.desk",
        name: "电动升降桌",
        family: .table,
        surface: .floor,
        width: 2.20, height: 0.86, depth: 0.78,
        x: 2.80, z: 0.49, elevation: 0,
        defaultWall: nil,
        stackable: true,
        collidable: true
    )

    /// 电竞椅（独立配件）。
    static let gamingChair = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000010"),
        itemID: "fixture.chair",
        name: "电竞椅",
        family: .seating,
        surface: .floor,
        width: 0.58, height: 1.18, depth: 0.58,
        x: 2.80, z: 1.28, elevation: 0,
        defaultWall: nil,
        stackable: false,
        collidable: true
    )

    /// 双联屏曲面显示器 + 气弹簧支架 + 屏幕挂灯（独立配件，默认置于桌面）。
    static let dualMonitors = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000011"),
        itemID: "fixture.monitors",
        name: "双联屏显示器",
        family: .screen,
        surface: .floor,
        width: 1.16, height: 0.58, depth: 0.22,
        x: 2.80, z: 0.24, elevation: 0.86,
        defaultWall: nil,
        stackable: false,
        collidable: true
    )

    /// 海景房水冷主机（独立配件，默认置于桌面右侧）。
    static let pcTower = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000012"),
        itemID: "fixture.pctower",
        name: "海景房水冷主机",
        family: .computer,
        surface: .floor,
        width: 0.26, height: 0.44, depth: 0.44,
        x: 3.58, z: 0.44, elevation: 0.86,
        defaultWall: nil,
        stackable: true,
        collidable: true
    )

    /// 机械键盘、桌垫与控制台套装（独立配件，默认置于桌面中央）。
    static let keyboardSet = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000013"),
        itemID: "fixture.keyboard",
        name: "机械键盘与桌垫",
        family: .computer,
        surface: .floor,
        width: 0.98, height: 0.13, depth: 0.40,
        x: 2.80, z: 0.58, elevation: 0.86,
        defaultWall: nil,
        stackable: false,
        collidable: false
    )

    /// 监听音箱、悬臂麦克风与耳机架（独立配件，默认置于桌面左侧）。
    static let deskAudio = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000014"),
        itemID: "fixture.audio",
        name: "监听音箱与麦克风",
        family: .computer,
        surface: .floor,
        width: 0.42, height: 0.34, depth: 0.36,
        x: 1.97, z: 0.44, elevation: 0.86,
        defaultWall: nil,
        stackable: false,
        collidable: true
    )

    /// 墙面六边形奇光板。
    ///
    /// 原来挂在后墙 x 3.05、高 1.95 —— 正好落在窗洞里，看起来像贴了几块彩色六边形
    /// 在玻璃上。后墙右段已经被串灯和软木板占满，所以改挂**左墙**、冰箱上方。
    static let nanoleaf = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000015"),
        itemID: "fixture.nanoleaf",
        name: "六边形奇光板",
        family: .light,
        surface: .wall,
        width: 0.90, height: 0.60, depth: 0.04,
        x: 0.14, z: 2.95, elevation: 1.65,
        defaultWall: .left,
        stackable: false
    )

    /// 窗台多肉盆栽。
    static let windowPlant = Spec(
        id: uuid("A1000000-0000-4000-8000-000000000016"),
        itemID: "fixture.winplant",
        name: "窗台多肉盆栽",
        family: .flora,
        surface: .wall,
        width: 0.20, height: 0.28, depth: 0.20,
        x: 4.00, z: 0.14, elevation: 1.15,
        defaultWall: .back,
        stackable: false
    )

    /// v4 拆分为独立可移动/可收起配件的书桌、电脑、椅子与窗台盆栽。
    static let v4AddedSpecs: [Spec] = [
        desk, gamingChair, dualMonitors, pcTower, keyboardSet,
        deskAudio, nanoleaf, windowPlant
    ]

    static let all: [Spec] = [
        wardrobe, airConditioner, nightstand, fairyLights, corkboard,
        guitar, miniFridge, mirror, shoeRack, hamper, doormat,
        coatRack, poster, beanbag,
        desk, gamingChair, dualMonitors, pcTower, keyboardSet,
        deskAudio, nanoleaf, windowPlant
    ]

    static let definitions: [RoomItemDefinition] = all.map(\.definition)

    private static let byItemID: [String: Spec] = Dictionary(
        all.map { ($0.itemID, $0) },
        uniquingKeysWith: { first, _ in first }
    )

    static func spec(itemID: String) -> Spec? {
        byItemID[itemID]
    }

    static func spec(id: UUID) -> Spec? {
        all.first { $0.id == id }
    }

    /// 把缺的装饰补进布局。只在新存档或老存档迁移时调一次 ——
    /// 每次加载都补的话，玩家主动删掉的衣柜会自己长回来。
    static func addingMissing(to layout: RoomLayout, specs: [Spec] = all) -> RoomLayout {
        var result = layout
        let present = Set(layout.placements.map(\.itemID))
        for spec in specs where !present.contains(spec.itemID) {
            result.insert(spec.placement())
        }
        return result
    }

    private static func uuid(_ string: String) -> UUID {
        // 写死的常量，格式错就是代码错，没有"降级"这一说。
        guard let value = UUID(uuidString: string) else {
            preconditionFailure("RoomFixture 的 UUID 写错了：\(string)")
        }
        return value
    }
}
