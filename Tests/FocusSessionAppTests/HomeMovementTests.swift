import XCTest
@testable import FocusSession

/// 移动与尺度的回归测试。
///
/// 这一组盯的是本轮修复的三个具体故障：
/// 1. 三维视图不再推进游戏时钟 → 人物完全不动；
/// 2. 速度 95 米/秒 → 一帧穿过整间屋子；
/// 3. 碰撞读的是旧槽位锚点 → 空地被挡、家具可穿。
final class HomeMovementTests: XCTestCase {
    // MARK: - 尺度

    func testRoomIsProportionalToRealFurniture() {
        // 双人床实测长 1.81 米（原版模型网格顶点算出来的）。
        // 床长应该占到房间进深的四分之一到一半之间，否则就是「屋子太大、家具太小」。
        let bedDepth = 1.81
        let ratio = bedDepth / RoomMetrics.depth
        XCTAssertGreaterThan(ratio, 0.25, "床相对房间太短，房间又变大了")
        XCTAssertLessThan(ratio, 0.50, "床相对房间太长，摆不下别的东西")

        // 房间面积落在真实一居室/大卧室的区间，不再是 72 平米的大厅。
        let area = RoomMetrics.width * RoomMetrics.depth
        XCTAssertGreaterThan(area, 20)
        XCTAssertLessThan(area, 45)
    }

    func testWalkableBoundsSitInsideTheRoom() {
        let bounds = HomeWorld.roomBounds
        XCTAssertGreaterThan(bounds.minX, 0)
        XCTAssertGreaterThan(bounds.minY, 0)
        XCTAssertLessThan(bounds.maxX, RoomMetrics.width)
        XCTAssertLessThan(bounds.maxY, RoomMetrics.depth)
    }

    func testSpawnAndInteractionPointsAreInsideTheWalkableArea() {
        let points: [(String, WorldPoint)] = [
            ("spawn", HomeWorld.roomSpawn),
            ("door", HomeWorld.roomDoorInteraction),
            ("desk", HomeWorld.deskSitPoint),
            ("mirror", HomeWorld.mirrorPoint)
        ]
        for (name, point) in points {
            XCTAssertTrue(
                HomeCollision.isInsideBounds(
                    point,
                    radius: HomeWorld.characterRadius,
                    bounds: HomeWorld.roomBounds
                ),
                "\(name) 落在可走区域外：\(point)"
            )
        }
    }

    // MARK: - 速度

    func testOneSecondOfWalkingCoversWalkSpeed() {
        let start = WorldPoint(x: 3.0, y: 3.0)
        var position = start
        // 一秒 = 60 帧 × 1/60 秒
        for _ in 0..<60 {
            position = HomeCollision.move(
                from: position,
                delta: WorldPoint(x: HomeWorld.walkSpeed / 60, y: 0),
                radius: HomeWorld.characterRadius,
                bounds: HomeWorld.roomBounds,
                obstacles: []
            )
        }
        XCTAssertEqual(position.x - start.x, HomeWorld.walkSpeed, accuracy: 0.05)
    }

    func testWalkSpeedIsAReasonableHumanPace() {
        // 人正常走路 1.2–1.8 米/秒，游戏里稍快一点，但绝不该是每秒几十米。
        XCTAssertGreaterThan(HomeWorld.walkSpeed, 1.0)
        XCTAssertLessThan(HomeWorld.walkSpeed, 5.0)
    }

    // MARK: - 碰撞

    func testFurnitureFromLayoutBlocksMovement() {
        // 在人物正前方摆一个 1×1 的柜子，人物不应该穿过去。
        let cabinet = RoomPlacement(itemID: "cabinet.tall", x: 3.0, z: 2.4)
        let layout = RoomLayout(placements: [cabinet])
        let obstacles = HomeWorld.collisionRects(layout: layout, scene: .room)

        XCTAssertFalse(obstacles.isEmpty, "布局里的家具应该产生碰撞框")

        var position = WorldPoint(x: 3.0, y: 3.4)
        for _ in 0..<120 {
            position = HomeCollision.move(
                from: position,
                delta: WorldPoint(x: 0, y: -0.05),
                radius: HomeWorld.characterRadius,
                bounds: HomeWorld.roomBounds,
                obstacles: obstacles
            )
        }
        XCTAssertGreaterThan(position.y, 2.4, "人物穿过了柜子")
    }

    func testLowFramerateCannotTunnelThroughThinFurniture() {
        // 一帧 0.1 秒（10fps）时位移 0.26 米，比很多家具的进深还大。
        // 连续扫掠必须挡住，只测终点的话会直接穿过去。
        let thin = WorldRect(x: 2.0, y: 2.0, width: 2.0, height: 0.12)
        let moved = HomeCollision.move(
            from: WorldPoint(x: 3.0, y: 2.6),
            delta: WorldPoint(x: 0, y: -1.2),
            radius: 0.24,
            bounds: WorldRect(x: 0, y: 0, width: 8, height: 8),
            obstacles: [thin]
        )
        XCTAssertGreaterThan(moved.y, 2.12, "低帧率下穿过了薄家具")
    }

    func testRugsDoNotBlockMovement() {
        let rug = RoomPlacement(itemID: "rug.round", x: 3.0, z: 3.0)
        let obstacles = HomeWorld.collisionRects(
            layout: RoomLayout(placements: [rug]),
            scene: .room
        )
        let rect = WorldRect(center: WorldPoint(x: 3.0, y: 3.0), width: 0.4, height: 0.4)
        XCTAssertFalse(
            obstacles.contains(where: { $0.intersects(rect) }),
            "地毯是地面装饰，不该挡人"
        )
    }

    func testNearestFreePointEscapesFromInsideFurniture() {
        let obstacle = WorldRect(center: WorldPoint(x: 3.0, y: 3.0), width: 1.2, height: 1.2)
        let stuck = WorldPoint(x: 3.0, y: 3.0)
        let free = HomeCollision.nearestFreePoint(
            to: stuck,
            radius: HomeWorld.characterRadius,
            bounds: HomeWorld.roomBounds,
            obstacles: [obstacle]
        )
        let resolved = try? XCTUnwrap(free)
        guard let resolved else { return XCTFail("找不到脱困落点") }
        XCTAssertFalse(
            HomeCollision.isBlocked(resolved, radius: HomeWorld.characterRadius, obstacles: [obstacle]),
            "脱困落点仍在障碍里"
        )
    }

    // MARK: - 家具造型

    func testEveryCatalogItemWithReplicaDataHasParts() {
        // 逐件造型数据必须覆盖目录里的每一条，缺一条就说明提取流水线漏了。
        let missing = MDSFurnitureSource.records
            .filter { MDSFurnitureGeometry.parts(for: $0.id) == nil }
            .map(\.id)
        XCTAssertTrue(missing.isEmpty, "这些家具没有逐件造型数据：\(missing.prefix(10))")
    }

    func testEveryCatalogItemHasReal3DMeshInArchive() {
        // 2018 件家具的原始 3D 网格必须全量收录在 MDSFurnitureMeshes.bin 中。
        XCTAssertEqual(MDSFurnitureMeshes.itemCount, MDSFurnitureSource.records.count)
        let missing = MDSFurnitureSource.records
            .filter { !MDSFurnitureMeshes.hasMesh(for: $0.id) }
            .map(\.id)
        XCTAssertTrue(missing.isEmpty, "这些家具缺少真实 3D 网格：\(missing.prefix(10))")

        for sampleID in ["mds.cozy.bed", "mds.bed6", "mds.picture.056", "mds.cupboard29", "mds.vase2"] {
            guard let mesh = MDSFurnitureMeshes.mesh(for: sampleID) else {
                XCTFail("\(sampleID) 无法解码 3D 网格")
                continue
            }
            XCTAssertGreaterThan(mesh.vertexCount, 20, "\(sampleID) 顶点数异常")
            XCTAssertFalse(mesh.elements.isEmpty, "\(sampleID) 子网格为空")
            let node = MDSFurnitureArt.node(for: sampleID, tint: nil)
            XCTAssertNotNil(node)
            XCTAssertEqual(node?.childNodes.count, 1)
            XCTAssertNotNil(node?.childNodes.first?.geometry)
        }
    }

    func testReplicaPartsStayInsideTheDeclaredFootprint() {
        // 造型必须和定义里的宽高深对得上，否则选中框、碰撞框会和模型错位。
        var checked = 0
        for record in MDSFurnitureSource.records {
            guard let parts = MDSFurnitureGeometry.parts(for: record.id) else { continue }
            let definition = record.definition
            var maxX: Float = 0
            var maxY: Float = 0
            var maxZ: Float = 0
            for part in parts {
                maxX = max(maxX, part.center.x + part.size.x / 2)
                maxY = max(maxY, part.center.y + part.size.y / 2)
                maxZ = max(maxZ, part.center.z + part.size.z / 2)
            }
            // 允许 5 厘米误差：部件是拟合出来的，不是精确包围盒。
            XCTAssertLessThanOrEqual(
                Double(maxX),
                definition.width + 0.05,
                "\(record.id) 的造型比定义宽"
            )
            XCTAssertLessThanOrEqual(
                Double(maxY),
                definition.height + 0.05,
                "\(record.id) 的造型比定义高"
            )
            XCTAssertLessThanOrEqual(
                Double(maxZ),
                definition.depth + 0.05,
                "\(record.id) 的造型比定义深"
            )
            checked += 1
        }
        XCTAssertGreaterThan(checked, 1500, "被校验的家具数量太少，说明数据没接上")
    }

    func testDifferentBedsHaveDifferentShapes() {
        // 这条是用户最直接的抱怨：不同床只是尺寸不同、外观一样。
        // 现在每张床的部件构成来自它自己的模型，必须能区分开。
        let bedIDs = MDSFurnitureSource.records
            .filter { $0.family == .bed }
            .map(\.id)
        XCTAssertGreaterThan(bedIDs.count, 20)

        var signatures: [String: String] = [:]
        for id in bedIDs {
            guard let parts = MDSFurnitureGeometry.parts(for: id) else { continue }
            // 用「部件数 + 每个部件的形状/相对尺寸」做签名
            let signature = parts
                .map { "\($0.shape.rawValue):\(Int($0.size.x * 100))x\(Int($0.size.y * 100))" }
                .sorted()
                .joined(separator: "|")
            signatures[id] = signature
        }
        let unique = Set(signatures.values)
        XCTAssertEqual(
            unique.count,
            signatures.count,
            "有床共用同一套造型，等于又回到了模板化"
        )
    }
    // MARK: - 房间缩放后存档不能留在墙外

    func testStarterLayoutStaysInsideTheRoom() {
        let layout = RoomCatalog.starterLayout()
        XCTAssertFalse(layout.placements.isEmpty)
        for placement in layout.placements {
            guard let definition = RoomCatalog.definition(id: placement.itemID) else {
                XCTFail("初始布局引用了不存在的家具：\(placement.itemID)")
                continue
            }
            let box = placement.footprint(definition: definition)
            XCTAssertGreaterThanOrEqual(box.minX, -0.001, "\(placement.itemID) 左侧出界")
            XCTAssertGreaterThanOrEqual(box.minZ, -0.001, "\(placement.itemID) 后侧出界")
            XCTAssertLessThanOrEqual(box.maxX, RoomMetrics.width + 0.001, "\(placement.itemID) 右侧出界")
            XCTAssertLessThanOrEqual(box.maxZ, RoomMetrics.depth + 0.001, "\(placement.itemID) 前侧出界")
        }
    }

    func testFittedLayoutPullsOldRoomCoordinatesBackInside() {
        // 9 × 8 房间时代的存档：床在 x=6.9、落地灯在 x=8.2、绿植在 z=5.8。
        // 缩小到 6.6 × 5.2 之后这些坐标全在墙外，读取时必须被收回来。
        let stale = RoomLayout(placements: [
            RoomPlacement(itemID: "bed.quilt", x: 6.90, z: 1.30),
            RoomPlacement(itemID: "lamp.paper", x: 8.20, z: 3.60),
            RoomPlacement(itemID: "plant.bloom", x: 2.30, z: 5.80),
            RoomPlacement(itemID: "rug.woven", x: 4.20, z: 4.60)
        ])
        let fitted = stale.fittedToCurrentRoom()
        XCTAssertEqual(fitted.placements.count, stale.placements.count, "不能悄悄丢家具")

        for placement in fitted.placements {
            guard let definition = RoomCatalog.definition(id: placement.itemID) else { continue }
            let box = placement.footprint(definition: definition)
            XCTAssertGreaterThanOrEqual(box.minX, -0.001, "\(placement.itemID) 仍然出界")
            XCTAssertGreaterThanOrEqual(box.minZ, -0.001, "\(placement.itemID) 仍然出界")
            XCTAssertLessThanOrEqual(box.maxX, RoomMetrics.width + 0.001, "\(placement.itemID) 仍然出界")
            XCTAssertLessThanOrEqual(box.maxZ, RoomMetrics.depth + 0.001, "\(placement.itemID) 仍然出界")
            XCTAssertNil(
                RoomRules.issue(for: placement, definition: definition, in: fitted, ignoring: placement.id),
                "\(placement.itemID) 拟合后仍然非法"
            )
        }
    }

    func testFittingIsIdempotent() {
        // 反复读取存档不能让家具慢慢漂走。
        let once = RoomLayout(placements: [
            RoomPlacement(itemID: "bed.quilt", x: 6.90, z: 1.30),
            RoomPlacement(itemID: "lamp.paper", x: 8.20, z: 3.60)
        ]).fittedToCurrentRoom()
        let twice = once.fittedToCurrentRoom()
        XCTAssertEqual(once.placements.map(\.x), twice.placements.map(\.x))
        XCTAssertEqual(once.placements.map(\.z), twice.placements.map(\.z))
    }
}

