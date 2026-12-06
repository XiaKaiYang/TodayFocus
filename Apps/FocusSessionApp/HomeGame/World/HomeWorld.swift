import CoreGraphics
import Foundation

enum HomeInteraction: Equatable, Sendable {
    case enterHouse
    case exitHouse
    case sitAtDesk
    case openMirror

    var prompt: String {
        switch self {
        case .enterHouse: "进屋"
        case .exitHouse: "出门"
        case .sitAtDesk: "坐下专注"
        case .openMirror: "照镜子换装"
        }
    }

    var symbolName: String {
        switch self {
        case .enterHouse: "door.left.hand.open"
        case .exitHouse: "door.left.hand.open"
        case .sitAtDesk: "chair.lounge"
        case .openMirror: "sparkles"
        }
    }
}

struct HomeWallPlacement: Equatable, Sendable {
    enum Axis: Equatable, Sendable {
        case leftWall
        case rightWall
    }

    let axis: Axis
    let along: Double
    let height: Double
    let width: Double
    let heightOnWall: Double
}

struct HomeSceneLayout: Sendable {
    let scene: HomeScene
    let camera: HomeCamera
    let bounds: WorldRect
    let spawnPoint: WorldPoint
    let fixedObstacles: [WorldRect]
}

enum HomeWorld {
    static let canvasSize = CGSize(width: 640, height: 400)
    static let characterRadius: Double = 0.24

    /// 房间尺寸统一由 `RoomMetrics` 提供，这里不再重复定义一份。
    static let roomWidth: Double = RoomMetrics.width
    static let roomDepth: Double = RoomMetrics.depth
    static let roomWallHeight: Double = RoomMetrics.height

    static let yardWidth: Double = 10
    static let yardDepth: Double = 9
    static let yardCamera = HomeCamera(originX: 312, originY: 82, scale: 1)
    static let roomCamera = HomeCamera(originX: 320, originY: 120, scale: 1)

    /// 可走区域。留出离墙 0.45 米，正好容下人物半径加上贴墙家具的进深。
    static let roomBounds = WorldRect(x: 0.45, y: 0.45, width: 5.7, height: 4.3)
    static let yardBounds = WorldRect(x: 0.6, y: 5.35, width: 8.8, height: 3.2)

    static let roomSpawn = WorldPoint(x: 5.35, y: 3.70)

    /// 门在前墙右侧（和门口鞋架、衣帽架那一侧对齐）。
    static let roomDoor = WorldPoint(x: 5.35, y: 5.20)
    static let roomDoorInteraction = WorldPoint(x: 5.35, y: 4.55)
    static let yardDoor = WorldPoint(x: 7.2, y: 4.95)
    static let yardDoorInteraction = WorldPoint(x: 7.2, y: 5.75)

    /// 书桌是固定件，位置必须和 `buildStudyStation()` 里的模型对齐，
    /// 否则会出现「人坐在空气里」。
    static let deskAnchor = WorldPoint(x: 3.05, y: 0.44)
    static let deskSitPoint = WorldPoint(x: 3.05, y: 1.20)
    static let deskStandPoint = WorldPoint(x: 3.05, y: 1.65)
    static let mirrorPoint = WorldPoint(x: 0.85, y: 3.75)

    static let houseRect = WorldRect(x: 2.7, y: 0.4, width: 6.4, height: 4.5)
    static let houseDoorX: Double = 5.35
    static let houseFrontY: Double = 5.2

    static let yardSpawn = WorldPoint(x: 6.9, y: 7.7)

    static let roomWindowAlong: ClosedRange<Double> = 1.6...3.4
    static let roomWindowHeight: ClosedRange<Double> = 1.32...2.78
    static let roomDoorwayAlong: ClosedRange<Double> = 4.6...6.1
    static let fireplaceAlong: ClosedRange<Double> = 6.0...7.7
    static let fireplaceHeight: Double = 2.25

    static func layout(for scene: HomeScene) -> HomeSceneLayout {
        switch scene {
        case .yard:
            return HomeSceneLayout(
                scene: .yard,
                camera: yardCamera,
                bounds: yardBounds,
                spawnPoint: yardSpawn,
                fixedObstacles: [
                    WorldRect(center: WorldPoint(x: 1.35, y: 6.15), width: 0.9, height: 0.9),
                    WorldRect(center: WorldPoint(x: 2.9, y: 6.2), width: 1.6, height: 0.7),
                    WorldRect(center: WorldPoint(x: 2.5, y: 8.15), width: 1.2, height: 0.7),
                    WorldRect(center: WorldPoint(x: 8.5, y: 8.4), width: 0.45, height: 0.45)
                ]
            )
        case .room:
            return HomeSceneLayout(
                scene: .room,
                camera: roomCamera,
                bounds: roomBounds,
                spawnPoint: roomSpawn,
                fixedObstacles: roomFixtureObstacles
            )
        }
    }

    /// 各槽位的「落地锚点」。
    ///
    /// 这是旧槽位体系留下的**存档兼容**数据，只在迁移旧档时用来还原家具位置。
    /// 运行时画面和碰撞都以 `RoomLayout` 为准，不再读这里。
    static func slotAnchor(for slot: FurnitureSlot) -> WorldPoint {
        switch slot {
        case .desk: WorldPoint(x: 4.67, y: 0.44)
        case .bed: WorldPoint(x: 1.05, y: 5.05)
        case .bookshelf: WorldPoint(x: 0.23, y: 0.93)
        case .rug: WorldPoint(x: 3.60, y: 4.60)
        case .plant: WorldPoint(x: 2.34, y: 5.62)
        case .lamp: WorldPoint(x: 6.55, y: 2.35)
        case .wallArt: WorldPoint(x: 0.2, y: 5.0)
        case .wallShelf: WorldPoint(x: 8.5, y: 0.2)
        case .windowSeat: WorldPoint(x: 6.07, y: 0.38)
        case .hearthPot: WorldPoint(x: 0.92, y: 3.62)
        case .wallClock: WorldPoint(x: 5.85, y: 0.2)
        }
    }

    static func wallPlacement(for slot: FurnitureSlot) -> HomeWallPlacement? {
        switch slot {
        case .wallArt:
            HomeWallPlacement(axis: .leftWall, along: 5.0, height: 2.15, width: 1.4, heightOnWall: 1.0)
        case .wallShelf:
            HomeWallPlacement(axis: .rightWall, along: 8.5, height: 2.15, width: 1.0, heightOnWall: 0.55)
        case .wallClock:
            HomeWallPlacement(axis: .rightWall, along: 5.85, height: 2.55, width: 0.75, heightOnWall: 0.8)
        default:
            nil
        }
    }

    /// 走路速度，单位米/秒。
    ///
    /// 房间是以米建模的，人物步速必须按同一套单位标定。
    /// 之前这里是 95，等于每秒横穿整间屋子 10 次 —— 之所以没人发现，
    /// 是因为三维视图当时根本没有推进游戏时钟。
    ///
    /// 1.35 m/s ≈ 4.9 km/h，是成年人正常步行速度；此前 1.9 m/s 已属快走，
    /// 而步态动画一个周期只走 0.69 米，脚在以 4 倍速打滑。
    static let walkSpeed: Double = 1.35

    /// 一个完整步态周期（左右各一步）前进的距离，由 `VRMAvatarRig` 的摆腿幅度决定
    /// （髋 +25°→−19°、腿长 0.94 米，离线逐相位量出来 1.26 米）。
    /// 改步态幅度必须同步改这里，否则脚会打滑。
    static let walkStrideLength: Double = 1.26

    /// 相位推进速率：由地速与步幅反推，保证支撑脚与地面同速。
    /// 以前是写死的 4.25（≈1.48 秒一个周期），和地速完全无关 —— 那是滑步的根源。
    static var walkPhaseRate: Double { 2 * Double.pi * walkSpeed / walkStrideLength }

    /// 固定设施占地。所有室内家具（含电动升降桌、全身镜等）现已全部纳入 `RoomLayout`，
    /// 由 `collisionRects(layout:scene:)` 动态计算碰撞，收起后不再空气墙挡路。
    static let roomFixtureObstacles: [WorldRect] = []

    static func collisionRects(for profile: HomeProfile, scene: HomeScene) -> [WorldRect] {
        var rects = layout(for: scene).fixedObstacles
        guard scene == .room else {
            return rects
        }
        for placement in profile.placedFurniture {
            guard
                let item = HomeCatalog.item(id: placement.itemID),
                item.collidable,
                !item.slot.isWallMounted
            else {
                continue
            }
            let anchor = slotAnchor(for: item.slot)
            rects.append(
                WorldRect(
                    center: anchor,
                    width: item.footprint.width,
                    height: item.footprint.depth
                )
            )
        }
        return rects
    }

    /// 从真实房间布局生成碰撞。
    ///
    /// 三维画面画的是 `RoomLayout`，碰撞也必须读同一份数据 ——
    /// 旧实现读的是 `profile.placedFurniture` 的槽位锚点，两套坐标早已错位，
    /// 于是出现「人走到空地被挡住」和「直接穿过沙发」。
    static func collisionRects(layout roomLayout: RoomLayout, scene: HomeScene) -> [WorldRect] {
        guard scene == .room else {
            return layout(for: scene).fixedObstacles
        }
        var rects = roomFixtureObstacles

        for placement in roomLayout.placements {
            guard let definition = RoomCatalog.definition(id: placement.itemID) else { continue }
            guard definition.collidable else { continue }

            // 挡路的判据看**立体占位**，不看挂载方式和写死的 0.9：
            // 摞在柜子上的花瓶、挂在高处的层板，脚下那块地是通的。
            // 人物只有 1.35 米，膝盖以下（35 厘米）没东西就不该拦住他。
            let volume = placement.volume(definition: definition)
            if volume.minY > 0.35 {
                continue
            }
            // 地毯一类的矮件不阻挡。低于 12 厘米就当它是地面装饰。
            if volume.height < 0.12, definition.surface == .floor {
                continue
            }

            let box = volume.footprint
            rects.append(
                WorldRect(
                    x: box.minX,
                    y: box.minZ,
                    width: max(0.02, box.width),
                    height: max(0.02, box.depth)
                )
            )
        }
        return rects
    }

    static func interaction(
        in scene: HomeScene,
        at position: WorldPoint,
        layout roomLayout: RoomLayout? = nil
    ) -> HomeInteraction? {
        switch scene {
        case .yard:
            if position.distance(to: yardDoorInteraction) <= 1.05 {
                return .enterHouse
            }
            return nil
        case .room:
            if position.distance(to: roomDoorInteraction) <= 0.8 {
                return .exitHouse
            }
            if let roomLayout {
                if let deskPlacement = roomLayout.placements.first(where: {
                    $0.itemID == RoomFixture.desk.itemID
                        || RoomCatalog.definition(id: $0.itemID)?.kind == .desk
                        || RoomCatalog.definition(id: $0.itemID)?.family == .table
                }) {
                    let anchor = WorldPoint(x: deskPlacement.x, y: deskPlacement.z)
                    if position.distance(to: anchor) <= 1.25 {
                        return .sitAtDesk
                    }
                }
                if let mirrorPlacement = roomLayout.placements.first(where: {
                    $0.itemID == RoomFixture.mirror.itemID
                }) {
                    let anchor = WorldPoint(x: mirrorPlacement.x, y: mirrorPlacement.z)
                    if position.distance(to: anchor) <= 0.95 {
                        return .openMirror
                    }
                }
            } else {
                if position.distance(to: deskAnchor) <= 1.05 {
                    return .sitAtDesk
                }
                if position.distance(to: mirrorPoint) <= 0.85 {
                    return .openMirror
                }
            }
            return nil
        }
    }
}

extension WorldPoint {
    func distance(to other: WorldPoint) -> Double {
        let dx = x - other.x
        let dy = y - other.y
        return (dx * dx + dy * dy).squareRoot()
    }

    func offset(dx: Double, dy: Double) -> WorldPoint {
        WorldPoint(x: x + dx, y: y + dy)
    }
}
