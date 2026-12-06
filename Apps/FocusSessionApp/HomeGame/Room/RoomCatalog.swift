import Foundation

/// 家具的静态目录。
///
/// 和 `HomeCatalog` 的分工：
/// - `HomeCatalog` 管**经济**（价格、解锁时长、文案、2D 精灵）—— 商店读它。
/// - `RoomCatalog` 管**物理**（尺寸、可放表面、能否镜像、吸附步进）—— 3D 房间读它。
///
/// 两边共用同一个 `itemID`，所以加一件家具要改两处，但各自只关心自己那半边，
/// 不会出现"为了改碰撞盒顺手把价格也改了"这种事。
enum RoomCatalog {
    /// 书桌是**固定件**：它是专注交互的锚点（`HomeWorld.deskAnchor`），
    /// 跟着自由摆放跑会让"坐下"的判定点和模型脱节。所以书桌不进摆放目录，
    /// 买不同款式只是换它的桌面材质。
    static let fixtureItemIDs: Set<String> = ["desk.oak", "desk.walnut"]

    /// 小屋原生的 20 件。手调美术，走经济系统（要买、要解锁）。
    static let native: [RoomItemDefinition] = [
        RoomItemDefinition(
            id: "bed.quilt", kind: .bed,
            width: 2.10, height: 0.55, depth: 2.35,
            mirrorable: true, colorable: true
        ),
        RoomItemDefinition(
            id: "bed.linen", kind: .bed,
            width: 2.10, height: 0.55, depth: 2.35,
            mirrorable: true, colorable: true
        ),
        RoomItemDefinition(
            id: "shelf.oak", kind: .bookshelf,
            width: 1.70, height: 2.40, depth: 0.40,
            colorable: true
        ),
        RoomItemDefinition(
            id: "shelf.painted", kind: .bookshelf,
            width: 1.70, height: 2.40, depth: 0.40,
            colorable: true
        ),
        RoomItemDefinition(
            id: "rug.woven", kind: .rug,
            width: 3.80, height: 0.02, depth: 2.80,
            collidable: false, colorable: true, snapDegrees: 15
        ),
        RoomItemDefinition(
            id: "rug.round", kind: .rug,
            width: 2.90, height: 0.02, depth: 2.90,
            collidable: false, colorable: true, snapDegrees: 15
        ),
        RoomItemDefinition(
            id: "plant.fern", kind: .plant,
            width: 0.70, height: 1.05, depth: 0.70,
            mirrorable: true, colorable: true
        ),
        RoomItemDefinition(
            id: "plant.bloom", kind: .plant,
            width: 0.70, height: 0.95, depth: 0.70,
            mirrorable: true, colorable: true
        ),
        RoomItemDefinition(
            id: "lamp.floor", kind: .lamp,
            width: 0.55, height: 1.65, depth: 0.55,
            colorable: true
        ),
        RoomItemDefinition(
            id: "lamp.paper", kind: .lamp,
            width: 0.60, height: 1.45, depth: 0.60,
            colorable: true
        ),
        RoomItemDefinition(
            id: "seat.cushion", kind: .windowSeat,
            width: 1.50, height: 0.55, depth: 0.90,
            mirrorable: true, colorable: true
        ),
        RoomItemDefinition(
            id: "seat.crate", kind: .windowSeat,
            width: 1.50, height: 0.55, depth: 0.90,
            mirrorable: true, colorable: true
        ),
        RoomItemDefinition(
            id: "pot.herb", kind: .hearthPot,
            width: 0.60, height: 0.70, depth: 0.60,
            mirrorable: true, colorable: true
        ),
        RoomItemDefinition(
            id: "pot.fern", kind: .hearthPot,
            width: 0.60, height: 0.70, depth: 0.60,
            mirrorable: true, colorable: true
        ),
        RoomItemDefinition(
            id: "art.sun", kind: .wallArt,
            surface: .wall,
            width: 1.40, height: 1.00, depth: 0.08,
            collidable: false, colorable: true, snapDegrees: 0,
            defaultWall: .back
        ),
        RoomItemDefinition(
            id: "art.botanical", kind: .wallArt,
            surface: .wall,
            width: 1.40, height: 1.00, depth: 0.08,
            collidable: false, colorable: true, snapDegrees: 0,
            defaultWall: .back
        ),
        RoomItemDefinition(
            id: "wallshelf.oak", kind: .wallShelf,
            surface: .wall,
            width: 1.50, height: 0.35, depth: 0.30,
            collidable: false, colorable: true, snapDegrees: 0,
            defaultWall: .left
        ),
        RoomItemDefinition(
            id: "wallshelf.spice", kind: .wallShelf,
            surface: .wall,
            width: 1.50, height: 0.35, depth: 0.30,
            collidable: false, colorable: true, snapDegrees: 0,
            defaultWall: .left
        ),
        RoomItemDefinition(
            id: "clock.round", kind: .wallClock,
            surface: .wall,
            width: 0.80, height: 0.80, depth: 0.10,
            collidable: false, colorable: true, snapDegrees: 0,
            defaultWall: .back
        ),
        RoomItemDefinition(
            id: "clock.square", kind: .wallClock,
            surface: .wall,
            width: 0.80, height: 0.80, depth: 0.10,
            collidable: false, colorable: true, snapDegrees: 0,
            defaultWall: .back
        )
    ]

    /// 全量目录 = 房间自带装饰 14 件 + 原生 20 件 + 从 MDS 复刻的 2018 件。
    ///
    /// 三批家具在同一个命名空间里靠前缀区分（`fixture.` / `mds.`），
    /// 所以这里能安全合并；万一将来撞了 id，用 `uniquingKeysWith`
    /// 保住先来的那个，不让它崩在启动路径上。
    static let all: [RoomItemDefinition] =
        RoomFixture.definitions + native + MDSFurnitureSource.definitions

    private static let byID: [String: RoomItemDefinition] = Dictionary(
        all.map { ($0.id, $0) },
        uniquingKeysWith: { first, _ in first }
    )

    static func definition(id: String) -> RoomItemDefinition? {
        byID[id]
    }

    static func definitions(for surface: RoomSurfaceKind) -> [RoomItemDefinition] {
        all.filter { $0.surface == surface }
    }

    static func isPlaceable(_ itemID: String) -> Bool {
        byID[itemID] != nil
    }

    /// 显示名：先看经济层（原生家具的名字在那里配了文案），
    /// 再看 MDS 表里的原始名，最后才退化成 id。
    static func displayName(for itemID: String) -> String {
        HomeCatalog.item(id: itemID)?.name
            ?? RoomFixture.spec(itemID: itemID)?.name
            ?? MDSFurnitureSource.names[itemID]
            ?? itemID
    }

    // MARK: - 初始布局

    /// 默认摆位。数字来自 `HomeSceneKitView` 里原来写死的那三件家具的世界坐标 ——
    /// 重构前长什么样，重构后第一眼还是什么样。
    ///
    /// 过一遍 `RoomRules.snapped`：那三个坐标是照"看起来对"摆的，
    /// 有几厘米压在离墙余量外面。不夹进来的话，玩家把床拿起来再放下，
    /// 位置会突然跳一下 —— 初始布局必须和规则自洽。
    static func starterLayout() -> RoomLayout {
        let authored = [
            RoomPlacement(itemID: "bed.quilt", x: 5.45, z: 1.25),
            RoomPlacement(itemID: "shelf.oak", x: 0.42, z: 1.72, rotation: 90),
            RoomPlacement(itemID: "rug.round", x: 3.60, z: 3.30)
        ]
        // 房间自带的装饰（衣柜、冰箱、海报……）也进布局。
        // 它们的美术还是 `HomeSceneKitView` 里那套手写代码，只是从此受摆放系统管，
        // 玩家能拖能删。坐标原样传进去，不经过 `snapped` —— 这些位置是逐件调出来的，
        // 夹一遍反而会挪位。
        return RoomFixture.addingMissing(to: RoomLayout(placements: authored.map(legalize)))
    }

    /// 把一件家具收进合法范围。定义缺失时原样返回。
    static func legalize(_ placement: RoomPlacement) -> RoomPlacement {
        guard let definition = definition(id: placement.itemID) else { return placement }
        return RoomRules.snapped(placement, definition: definition)
    }

    // MARK: - 整理房间

    /// 标准摆位：每件家具的**设计坐标**。
    ///
    /// 和 `starterLayout()` 的分工：
    /// - `starterLayout()` 只在空房间里铺一遍，`addingMissing` 只补**缺**的那几件，
    ///   已经存在的家具一个都不碰。
    /// - `tidyLayout(preserving:)` 是「整理」—— 把屋里现有的家具按这张表**回正**。
    ///
    /// 之所以需要它：这套坐标是逐件调出来的（桌面上摞着显示器、键盘、主机、音箱，
    /// 吉他横在书柜顶，床头柜卡在床沿……），但玩家一旦拖过一件，几件之间的
    /// 相对关系就散了 —— 显示器悬在半空、椅子跑到房间另一头。每次更新再加几件新
    /// 家具，散得更彻底。与其让玩家自己一件件拖回去，不如给一个「一键回正」。
    ///
    /// **保留每件家具的 `id`**：渲染层按 id 复用节点，换 id 会让整屋子重建一遍、
    /// 画面闪一下。染色 / 缩放 / 镜像这些外观选择也原样保留 —— 整理的是位置，
    /// 不是玩家的审美。
    ///
    /// 表里没有的家具（玩家后来买的）不动，留在原地。
    static func tidyLayout(preserving layout: RoomLayout) -> RoomLayout {
        /// (itemID, x, z, rotation, elevation)
        var authored: [(String, Double, Double, Double, Double)] = [
            ("bed.quilt", 5.45, 1.25, 0, 0),
            ("shelf.oak", 0.42, 1.72, 90, 0),
            ("rug.round", 3.60, 3.30, 0, 0)
        ]
        authored += RoomFixture.all.map {
            ($0.itemID, $0.x, $0.z, $0.defaultRotation, $0.elevation)
        }

        // 同一个 itemID 可能有多个实例（玩家复制过）。按出现顺序一一对应，
        // 多余的实例不动 —— 把它们摞到同一格只会更难收拾。
        var available: [String: [RoomPlacement]] = [:]
        for placement in layout.placements {
            available[placement.itemID, default: []].append(placement)
        }

        var result: [RoomPlacement] = []
        var consumed = Set<UUID>()
        for (itemID, x, z, rotation, elevation) in authored {
            guard var existing = available[itemID]?.first(where: { !consumed.contains($0.id) })
            else { continue }
            existing.x = x
            existing.z = z
            existing.rotation = rotation
            existing.elevation = elevation
            consumed.insert(existing.id)
            result.append(legalize(existing))
        }
        // 表里没有的（玩家自购 / 复制出来的）原样留在屋里。
        for placement in layout.placements where !consumed.contains(placement.id) {
            result.append(placement)
        }
        return RoomLayout(placements: result)
    }

    /// 给新买的家具找一个不打架的落点。
    ///
    /// 从房间中心开始做螺旋扩散搜索，找不到就退回中心 —— 宁可叠着让玩家自己拖，
    /// 也不要因为"放不下"而拒绝一次已经付过钱的购买。
    static func suggestedSpot(
        for definition: RoomItemDefinition,
        in layout: RoomLayout,
        occupying: [RoomFootprintBox] = []
    ) -> (x: Double, z: Double, rotation: Double, elevation: Double) {
        if definition.surface == .wall {
            let side = definition.defaultWall ?? .back
            let along = side == .back
                ? (RoomMetrics.width / 2)
                : (RoomMetrics.depth / 2)
            let position = wallPosition(side: side, along: along, elevation: 1.65)
            return (position.x, position.z, side.facingDegrees, 1.65)
        }

        let occupied = layout.placements.compactMap { placement -> RoomFootprintBox? in
            guard
                let def = RoomCatalog.definition(id: placement.itemID),
                def.collidable
            else {
                return nil
            }
            // 摞在柜子上的花瓶不占地面 —— 它脚下那块地是柜子的。
            guard placement.volume(definition: def).minY < 0.10 else { return nil }
            return placement.footprint(definition: def)
        } + occupying

        let step = 0.45
        let centerX = RoomMetrics.width / 2
        let centerZ = RoomMetrics.depth / 2
        var radius = 0.0
        while radius <= 4.0 {
            var angle = 0.0
            while angle < 360 {
                let radians = angle * .pi / 180
                let x = centerX + cos(radians) * radius
                let z = centerZ + sin(radians) * radius
                let candidate = RoomPlacement(
                    itemID: definition.id, x: x, z: z, rotation: 0
                )
                let box = candidate.footprint(definition: definition)
                let insideBounds =
                    box.minX >= RoomMetrics.floorMargin
                    && box.maxX <= RoomMetrics.width - RoomMetrics.floorMargin
                    && box.minZ >= RoomMetrics.floorMargin
                    && box.maxZ <= RoomMetrics.depth - RoomMetrics.floorMargin
                let clear = !occupied.contains { $0.intersects(box) }
                if insideBounds, clear {
                    return (x, z, 0, 0)
                }
                angle += 30
            }
            radius += step
        }
        return (centerX, centerZ, 0, 0)
    }

    /// 挂墙物品的落点：`along` 是沿墙的坐标，`elevation` 是挂高。
    static func wallPosition(
        side: RoomWallSide,
        along: Double,
        elevation: Double
    ) -> (x: Double, z: Double) {
        switch side {
        case .back:
            return (along, RoomMetrics.wallInset)
        case .left:
            return (RoomMetrics.wallInset, along)
        }
    }
}

extension RoomLayout {
    /// 把存档里的每一件家具重新收进**当前**房间。
    ///
    /// 房间尺度会随版本调整（9 × 8 → 6.6 × 5.2）。存档里存的是绝对坐标，
    /// 按老房间摆好的位置到了新房间就可能落在墙外 —— 表现出来就是
    /// 一件家具飘在房间外的黑暗里。这里逐件重新吸附。
    ///
    /// **只修「收不进房间」，不修重叠，也不重算高度。** 这两条都是踩过的坑：
    ///
    /// - 以前一旦吸附后仍然非法（重叠）就用 `suggestedSpot` 换位置。但重叠往往
    ///   是玩家自己摆出来的，每次启动都被强行拆开，家具就会在两次启动之间
    ///   自己挪 —— 表现就是"每次更新都得重新摆一遍"。
    /// - 以前把 `layout` 传进 `snapped`，让它按「脚下踩着谁」重算 `elevation`。
    ///   宿主（比如书桌）被挪走后，桌上的显示器每次启动都往下掉一级，最后落到地上。
    ///   高度是绝对量，读档时不该重算。
    ///
    /// 保留原 `id`，因为渲染层按 id 复用节点，换 id 会让整屋子重建一遍。
    func fittedToCurrentRoom() -> RoomLayout {
        var kept: [RoomPlacement] = []
        for placement in placements {
            guard let definition = RoomCatalog.definition(id: placement.itemID) else { continue }
            let context = RoomLayout(placements: kept)
            var fitted = RoomRules.snapped(placement, definition: definition)
            if case .outOfBounds? = RoomRules.issue(
                for: fitted, definition: definition, in: context, ignoring: fitted.id
            ) {
                let spot = RoomCatalog.suggestedSpot(for: definition, in: context)
                fitted = RoomRules.snapped(
                    RoomPlacement(
                        id: placement.id,
                        itemID: placement.itemID,
                        x: spot.x,
                        z: spot.z,
                        rotation: spot.rotation,
                        scale: placement.scale,
                        elevation: placement.elevation,
                        colorHex: placement.colorHex,
                        mirrored: placement.mirrored
                    ),
                    definition: definition
                )
            }
            kept.append(fitted)
        }
        return RoomLayout(placements: kept)
    }
}
