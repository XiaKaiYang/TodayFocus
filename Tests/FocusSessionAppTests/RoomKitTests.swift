import XCTest
@testable import FocusSession

/// RoomKit 的行为契约。
///
/// 这一层刻意不依赖 SceneKit，所以这里能直接跑：拖动、吸附、撤销、存档
/// 全部在没有渲染器的情况下验证。渲染器只负责"把屏幕点投到房间平面"和"画出来"，
/// 一旦发现拖动不对，先来这里看规则，别去 3D 里调数字。
@MainActor
final class RoomKitTests: XCTestCase {

    // MARK: - 目录完整性

    func testEveryDefinitionHasPositiveExtent() {
        for definition in RoomCatalog.all {
            XCTAssertGreaterThan(definition.width, 0, "\(definition.id) 宽度必须为正")
            XCTAssertGreaterThan(definition.height, 0, "\(definition.id) 高度必须为正")
            XCTAssertGreaterThan(definition.depth, 0, "\(definition.id) 深度必须为正")
            XCTAssertGreaterThanOrEqual(definition.snapDegrees, 0, "\(definition.id) 吸附步进不能为负")
            if definition.surface == .floor {
                // 落地家具由玩家自己转，必须有一个吸附步进；挂墙件的朝向由墙决定，
                // 步进写 0 是"不参与吸附"的显式表达。
                XCTAssertGreaterThan(definition.snapDegrees, 0, "\(definition.id) 落地件必须有吸附步进")
            }
        }
    }

    func testEveryDefinitionIsSellableInHomeCatalog() {
        // 原生家具是"商品"：房间里的名字必须和商店里的一致，
        // 否则玩家会以为买到了别的东西。复刻来的 2018 件不走经济系统，
        // 它们没有价格也没有商店条目，名字直接来自 MDS 表。
        for definition in RoomCatalog.native {
            XCTAssertNotNil(
                HomeCatalog.item(id: definition.id),
                "\(definition.id) 在 HomeCatalog 里不存在，房间和商店会对不上"
            )
        }
        for record in MDSFurnitureSource.records {
            XCTAssertNil(
                HomeCatalog.item(id: record.id),
                "\(record.id) 是复刻素材，不该出现在商店里"
            )
            XCTAssertEqual(RoomCatalog.displayName(for: record.id), record.name, "复刻家具的显示名应来自 MDS 表")
        }
    }

    // MARK: - MDS 复刻目录

    func testMDSCatalogCoversEveryFamily() {
        XCTAssertEqual(MDSFurnitureSource.records.count, 2018, "复刻家具应为 2018 件")
        XCTAssertEqual(
            Set(MDSFurnitureSource.records.map(\.id)).count,
            MDSFurnitureSource.records.count,
            "复刻家具的 id 必须唯一"
        )
        XCTAssertEqual(
            Set(MDSFurnitureSource.records.map(\.family)),
            Set(RoomItemFamily.allCases),
            "23 个族都必须有家具，否则家具库会出现空分栏"
        )
    }

    func testMDSDefinitionsFitInsideTheRoom() {
        for record in MDSFurnitureSource.records {
            let definition = record.definition
            XCTAssertGreaterThan(definition.width, 0, "\(definition.id) 宽度必须为正")
            XCTAssertLessThanOrEqual(definition.width, 5.0, "\(definition.id) 比房间还宽")
            XCTAssertLessThanOrEqual(definition.depth, 5.0, "\(definition.id) 比房间还深")
            XCTAssertLessThanOrEqual(definition.height, 3.3, "\(definition.id) 顶到天花板了")
            XCTAssertNotEqual(definition.seed, 0, "\(definition.id) 必须有 seed，否则配色每次重建都变")
            XCTAssertEqual(RoomCatalog.definition(id: definition.id)?.id, definition.id, "\(definition.id) 必须能反查")
        }
    }

    func testNativeAndMDSIDsDoNotCollide() {
        let native = Set(RoomCatalog.native.map(\.id))
        let replicated = Set(MDSFurnitureSource.records.map(\.id))
        XCTAssertTrue(native.isDisjoint(with: replicated), "原生与复刻家具的 id 不能撞")
        XCTAssertEqual(RoomCatalog.all.count, RoomFixture.definitions.count + native.count + replicated.count, "全量目录应该是三批之和")
    }

    func testEveryFamilyBuildsGeometry() {
        // 每个族的建模器至少得产出一点东西 —— 空节点在房间里就是"看不见的家具"。
        for family in RoomItemFamily.allCases {
            guard let record = MDSFurnitureSource.records(in: family).first else {
                XCTFail("\(family.rawValue) 没有家具")
                continue
            }
            let node = RoomFurnitureArt.node(for: record.definition, tint: nil)
            XCTAssertGreaterThan(node.childNodes.count, 0, "\(family.rawValue) 的建模器没产出任何节点")
        }
    }

    func testPlacingAReplicatedItemIsLegalAndUndoable() {
        let editor = RoomEditor(layout: RoomCatalog.starterLayout())
        editor.beginEditing()
        let before = editor.layout.placements.count

        XCTAssertTrue(editor.place(itemID: "mds.bed6"), "复刻家具应该能摆进屋里")
        XCTAssertEqual(editor.layout.placements.count, before + 1)
        XCTAssertTrue(editor.canUndo)

        if let placed = editor.layout.placements.last,
           let definition = RoomCatalog.definition(id: placed.itemID) {
            XCTAssertNil(
                RoomRules.issue(for: placed, definition: definition, in: editor.layout, ignoring: placed.id),
                "家具库的自动落点必须自己就是合法的"
            )
        }

        editor.undo()
        XCTAssertEqual(editor.layout.placements.count, before, "撤销之后应该回到原状")
    }

    func testPlacingAReplicatedWallItemSticksToTheWall() {
        let editor = RoomEditor(layout: RoomLayout())
        editor.beginEditing()
        XCTAssertTrue(editor.place(itemID: "mds.picture.056"), "挂墙画应该能摆进屋里")

        guard
            let art = editor.layout.placements.first,
            let definition = RoomCatalog.definition(id: art.itemID)
        else {
            return XCTFail("没摆上去")
        }
        XCTAssertEqual(definition.surface, .wall)
        XCTAssertEqual(art.z, RoomMetrics.wallInset, accuracy: 0.02, "挂画应该贴在后墙")
        XCTAssertGreaterThanOrEqual(art.elevation, RoomMetrics.wallMinElevation, "挂高不能低于下限")
    }

    func testFixturesAreNotPlaceable() {
        // 书桌是专注交互的锚点，不能被玩家拖走。
        for itemID in RoomCatalog.fixtureItemIDs {
            XCTAssertFalse(
                RoomCatalog.isPlaceable(itemID),
                "\(itemID) 是固定件，不该出现在自由摆放目录里"
            )
        }
    }

    func testWallItemsDeclareAWall() {
        for definition in RoomCatalog.all where definition.surface == .wall {
            XCTAssertNotNil(definition.defaultWall, "\(definition.id) 是挂墙件，必须声明默认墙面")
        }
    }

    // MARK: - 初始布局自洽

    func testStarterLayoutPassesEveryRule() {
        let layout = RoomCatalog.starterLayout()
        XCTAssertFalse(layout.isEmpty)

        for placement in layout.placements {
            guard let definition = RoomCatalog.definition(id: placement.itemID) else {
                XCTFail("初始布局里有未知家具 \(placement.itemID)")
                continue
            }
            XCTAssertNil(
                RoomRules.issue(for: placement, definition: definition, in: layout, ignoring: placement.id),
                "初始布局里的 \(placement.itemID) 本身就违规，玩家拿起来再放下会跳位置"
            )
        }
    }

    // MARK: - 吸附

    func testRotationSnapsToNearestStep() {
        XCTAssertEqual(RoomRules.snapRotation(10, step: 45), 0)
        XCTAssertEqual(RoomRules.snapRotation(30, step: 45), 45)
        XCTAssertEqual(RoomRules.snapRotation(-50, step: 45), 315)
        XCTAssertEqual(RoomRules.snapRotation(370, step: 45), 0)
    }

    func testNormalizedDegreesWrapsIntoZeroToThreeSixty() {
        XCTAssertEqual(RoomRules.normalizedDegrees(-90), 270)
        XCTAssertEqual(RoomRules.normalizedDegrees(720), 0)
        XCTAssertEqual(RoomRules.normalizedDegrees(359), 359)
    }

    func testWallItemIsPushedOntoItsWallAndClampedVertically() {
        guard let definition = RoomCatalog.definition(id: "art.sun") else {
            return XCTFail("缺少 art.sun 定义")
        }

        // 故意给一个"离墙很远 + 挂得很低"的落点。
        let raw = RoomPlacement(itemID: "art.sun", x: 3.0, z: 2.0, rotation: 37, elevation: 0.1)
        let snapped = RoomRules.snapped(raw, definition: definition)

        XCTAssertEqual(snapped.z, RoomMetrics.wallInset, accuracy: 0.0001, "挂画必须贴在后墙上")
        XCTAssertEqual(snapped.rotation, RoomWallSide.back.facingDegrees, accuracy: 0.0001)
        XCTAssertGreaterThanOrEqual(snapped.elevation, RoomMetrics.wallMinElevation)
        XCTAssertLessThanOrEqual(snapped.elevation, RoomMetrics.wallMaxElevation)
    }

    func testFloorItemIsKeptInsideTheRoom() {
        guard let definition = RoomCatalog.definition(id: "plant.fern") else {
            return XCTFail("缺少 plant.fern 定义")
        }

        // 拖到房间外面的负坐标。
        let raw = RoomPlacement(itemID: "plant.fern", x: -3, z: -2)
        let snapped = RoomRules.snapped(raw, definition: definition)
        let box = snapped.footprint(definition: definition)

        XCTAssertGreaterThanOrEqual(box.minX, RoomMetrics.floorMargin - 0.0001)
        XCTAssertGreaterThanOrEqual(box.minZ, RoomMetrics.floorMargin - 0.0001)
    }

    // MARK: - 校验

    func testTwoOverlappingFloorItemsConflict() {
        guard
            let definition = RoomCatalog.definition(id: "plant.fern"),
            let other = RoomCatalog.definition(id: "lamp.floor")
        else {
            return XCTFail("缺少植物或落地灯定义")
        }

        let a = RoomPlacement(itemID: "plant.fern", x: 4.5, z: 4.0)
        let b = RoomPlacement(itemID: "lamp.floor", x: 4.6, z: 4.0)
        let layout = RoomLayout(placements: [a, b])

        guard case .overlaps = RoomRules.issue(for: b, definition: other, in: layout, ignoring: b.id) else {
            return XCTFail("两件落地家具叠在一起却没报重叠")
        }
        // 拖动时必须忽略自身，否则一件家具会"和自己重叠"，永远拖不动。
        // 这里换一个远处的位置，确认忽略自身之后确实不报错。
        var far = a
        far.x = 2.0
        far.z = 2.0
        XCTAssertNil(
            RoomRules.issue(for: far, definition: definition, in: layout, ignoring: far.id),
            "忽略自身 + 挪到空位之后不该再报重叠"
        )
    }

    func testRugDoesNotBlockOtherFurniture() {
        guard
            let rug = RoomCatalog.definition(id: "rug.round"),
            let plant = RoomCatalog.definition(id: "plant.fern")
        else {
            return XCTFail("缺少地毯或植物定义")
        }
        let rugPlacement = RoomPlacement(itemID: "rug.round", x: 4.5, z: 4.0)
        let plantPlacement = RoomPlacement(itemID: "plant.fern", x: 4.5, z: 4.0)
        let layout = RoomLayout(placements: [rugPlacement, plantPlacement])

        XCTAssertNil(
            RoomRules.issue(for: plantPlacement, definition: plant, in: layout, ignoring: plantPlacement.id),
            "地毯不参与碰撞，植物应该能放在地毯上"
        )
    }

    func testWallItemsOnTheSameWallCannotStack() {
        guard
            let art = RoomCatalog.definition(id: "art.sun"),
            let clock = RoomCatalog.definition(id: "clock.round")
        else {
            return XCTFail("缺少挂画或挂钟定义")
        }
        let artPlacement = RoomPlacement(
            itemID: "art.sun", x: 4.0, z: RoomMetrics.wallInset, elevation: 1.8
        )
        let clockPlacement = RoomPlacement(
            itemID: "clock.round", x: 4.2, z: RoomMetrics.wallInset, elevation: 1.8
        )
        let layout = RoomLayout(placements: [artPlacement, clockPlacement])

        XCTAssertNotNil(
            RoomRules.issue(for: clockPlacement, definition: clock, in: layout, ignoring: clockPlacement.id),
            "同一面墙上重叠挂两件应该被拒绝"
        )

        // 挪开一点就合法。
        var moved = clockPlacement
        moved.x = 6.6
        XCTAssertNil(RoomRules.issue(for: moved, definition: clock, in: layout, ignoring: moved.id))
    }

    // MARK: - 命中测试

    func testHitTestReturnsTheFrontmostItem() {
        let back = RoomPlacement(itemID: "rug.round", x: 4.5, z: 2.5)
        let front = RoomPlacement(itemID: "plant.fern", x: 4.5, z: 3.5)
        let layout = RoomLayout(placements: [back, front])

        let hit = RoomRules.placement(at: (x: 4.5, z: 3.5), in: layout)
        XCTAssertEqual(hit?.id, front.id, "点到的应该是更靠镜头（z 更大）的那件")
    }

    func testHitTestIgnoresWallItems() {
        let art = RoomPlacement(itemID: "art.sun", x: 4.5, z: RoomMetrics.wallInset, elevation: 1.8)
        let layout = RoomLayout(placements: [art])
        XCTAssertNil(
            RoomRules.placement(at: (x: 4.5, z: RoomMetrics.wallInset), in: layout),
            "挂墙件不在房间平面上，平面命中测试不该命中它"
        )
    }

    // MARK: - 命令栈

    func testCommandStackUndoRedoRestoresExactLayout() {
        var layout = RoomCatalog.starterLayout()
        let before = layout
        let stack = RoomCommandStack()

        let extra = RoomPlacement(itemID: "plant.fern", x: 4.5, z: 6.0)
        stack.execute(PlaceRoomCommand(placement: extra), on: &layout)
        XCTAssertEqual(layout.placements.count, before.placements.count + 1)

        XCTAssertNotNil(stack.undo(on: &layout))
        XCTAssertEqual(layout, before, "撤销后必须一字不差地回到原样")

        XCTAssertNotNil(stack.redo(on: &layout))
        XCTAssertNotNil(layout.placement(id: extra.id))
    }

    func testCommandStackIsBounded() {
        var layout = RoomLayout()
        let stack = RoomCommandStack(limit: 3)
        for index in 0..<10 {
            let placement = RoomPlacement(itemID: "plant.fern", x: Double(index), z: 1)
            stack.execute(PlaceRoomCommand(placement: placement), on: &layout)
        }
        XCTAssertEqual(stack.undoStack.count, 3, "撤销栈必须封顶，否则连拖几十次会吃内存")
    }

    func testRecordDoesNotReapplyTheChange() {
        var layout = RoomCatalog.starterLayout()
        guard let placement = layout.placements.first else { return XCTFail("空布局") }

        var moved = placement
        moved.x += 1.0
        layout.replace(moved)

        let stack = RoomCommandStack()
        stack.record(TransformRoomCommand(before: placement, after: moved, label: "挪动"))

        XCTAssertEqual(layout.placement(id: moved.id)?.x ?? 0, moved.x, accuracy: 0.0001,
                       "record 不该再 apply 一次，否则松手会跳一格")

        XCTAssertNotNil(stack.undo(on: &layout))
        XCTAssertEqual(layout.placement(id: placement.id)?.x ?? 0, placement.x, accuracy: 0.0001)
    }

    // MARK: - 编辑器（拖动全流程）

    func testDragCommitsAndUndoRestoresPosition() {
        let editor = RoomEditor(layout: RoomCatalog.starterLayout())
        editor.beginEditing()

        guard let bed = editor.layout.first(itemID: "bed.quilt") else {
            return XCTFail("初始布局里没有床")
        }

        XCTAssertTrue(editor.beginDrag(id: bed.id, at: RoomPoint(x: bed.x, z: bed.z)))
        editor.drag(to: RoomPoint(x: bed.x, z: bed.z + 0.6))
        let dragged = editor.layout.placement(id: bed.id)
        XCTAssertNotEqual(dragged?.z, bed.z, "拖动应该改变位置")
        editor.endDrag()

        XCTAssertTrue(editor.canUndo, "一次成功的拖动必须进撤销栈")
        editor.undo()

        XCTAssertEqual(
            editor.layout.placement(id: bed.id)?.z ?? 0, bed.z, accuracy: 0.0001,
            "撤销拖动应该回到起点"
        )
    }

    func testDragIntoAnIllegalSpotRevertsOnRelease() {
        // 两张单人床并排放，把其中一张拖到另一张身上 —— 这是真的放不下：
        // 两张床高度区间完全重合，而且占地一样大，摞不上去。
        //
        // 这里不能拿"拖到房间外面"当非法样本：`snapped` 会把坐标夹回房间里，
        // 夹回来之后落在墙边通常是合法的（床能滑到挂墙书架底下）。
        let editor = RoomEditor(layout: RoomLayout(placements: [
            RoomPlacement(itemID: "bed.quilt", x: 2.0, z: 1.5),
            RoomPlacement(itemID: "bed.quilt", x: 4.6, z: 1.5)
        ]))
        editor.beginEditing()

        guard let mover = editor.layout.placements.last else {
            return XCTFail("布局没建起来")
        }
        let origin = mover

        XCTAssertTrue(editor.beginDrag(id: mover.id, at: RoomPoint(x: mover.x, z: mover.z)))
        editor.drag(to: RoomPoint(x: 2.0, z: 1.5))
        XCTAssertNotNil(editor.issue, "叠在另一张床上必须标红")
        editor.endDrag()

        XCTAssertNil(editor.issue, "松手后提示要清掉")
        XCTAssertEqual(
            editor.layout.placement(id: origin.id)?.x ?? 0, origin.x, accuracy: 0.0001,
            "非法落点必须弹回起点"
        )
        XCTAssertFalse(editor.canUndo, "被弹回的拖动不该留下撤销记录")
    }

    func testBedCannotStackOnAnotherBed() {
        let bottom = RoomPlacement(itemID: "bed.quilt", x: 3.0, z: 2.0)
        let layout = RoomLayout(placements: [bottom])
        guard let bed = RoomCatalog.definition(id: "bed.quilt") else {
            return XCTFail("目录里缺 bed.quilt")
        }
        let placed = RoomRules.snapped(
            RoomPlacement(itemID: bed.id, x: 3.0, z: 2.0),
            definition: bed,
            in: layout
        )
        XCTAssertEqual(placed.elevation, 0, accuracy: 0.001, "占地一样大的东西不该摞在一起")
    }

    func testRotateSelectedAdvancesByFortyFiveDegrees() {
        let editor = RoomEditor(layout: RoomCatalog.starterLayout())
        editor.beginEditing()

        guard let bed = editor.layout.first(itemID: "bed.quilt") else {
            return XCTFail("初始布局里没有床")
        }
        editor.select(bed.id)

        XCTAssertTrue(editor.rotateSelected(by: 45))
        let rotation = editor.layout.placement(id: bed.id)?.rotation ?? -1
        XCTAssertEqual(rotation, RoomRules.normalizedDegrees(bed.rotation + 45), accuracy: 0.0001)
    }

    func testDeleteThenUndoBringsItemBack() {
        let editor = RoomEditor(layout: RoomCatalog.starterLayout())
        editor.beginEditing()

        guard let plant = editor.layout.first(itemID: "rug.round") else {
            return XCTFail("初始布局里没有地毯")
        }
        editor.select(plant.id)

        XCTAssertTrue(editor.deleteSelected())
        XCTAssertNil(editor.layout.placement(id: plant.id))
        XCTAssertNil(editor.selectedID, "删掉之后选中态要清空")

        editor.undo()
        XCTAssertNotNil(editor.layout.placement(id: plant.id))
    }

    func testPlaceRejectsNothingAndSelectsTheNewItem() {
        let editor = RoomEditor(layout: RoomLayout())
        editor.beginEditing()

        XCTAssertTrue(editor.place(itemID: "plant.fern"))
        XCTAssertEqual(editor.layout.placements.count, 1)
        XCTAssertEqual(editor.selectedID, editor.layout.placements.first?.id, "刚摆上的应该自动选中")
        XCTAssertTrue(editor.canUndo)
    }

    func testDuplicateRejectsWhenThereIsNoRoomLeft() {
        let editor = RoomEditor(layout: RoomLayout())
        editor.beginEditing()
        XCTAssertTrue(editor.place(itemID: "bed.quilt"))

        // 把房间填满到复制不下为止：复制失败时必须给出提示而不是静默什么都不做。
        var attempts = 0
        while editor.duplicateSelected(), attempts < 40 {
            attempts += 1
        }
        XCTAssertLessThan(attempts, 40, "复制应该有上限，不该无限铺满")
        if !editor.canUndo { return }
        // 失败的复制会留下一条 issue，提示玩家为什么放不下。
        XCTAssertNotNil(editor.issue)
    }

    // MARK: - 存档

    func testColumnarCodingRoundTrip() throws {
        let layout = RoomCatalog.starterLayout()
        let data = try JSONEncoder().encode(layout)
        let decoded = try JSONDecoder().decode(RoomLayout.self, from: data)
        XCTAssertEqual(decoded, layout)
    }

    func testColumnarCodingUsesParallelArrays() throws {
        let layout = RoomCatalog.starterLayout()
        let data = try JSONEncoder().encode(layout)
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        // 列式存档：顶层是 9 个平行数组，不是一组对象。
        XCTAssertEqual(object["itemIDs"] as? [String], layout.placements.map(\.itemID))
        XCTAssertEqual((object["xs"] as? [Double])?.count, layout.placements.count)
        XCTAssertNil(object["placements"], "不该退化成逐对象存档")
    }

    func testTruncatedColumnsDecodeWithoutCrashing() throws {
        // 手工造一份"某一列被截断"的存档。
        let json = """
        {
          "ids": ["\(UUID().uuidString)", "\(UUID().uuidString)"],
          "itemIDs": ["plant.fern", "lamp.floor"],
          "xs": [3.0],
          "zs": [3.0, 4.0],
          "rotations": [0, 0],
          "scales": [1, 1],
          "elevations": [0, 0],
          "colors": [null, null],
          "mirrors": [false, false]
        }
        """
        let decoded = try JSONDecoder().decode(RoomLayout.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.placements.count, 1, "列长不一致时按最短的收口，不能崩也不能错位")
    }

    // MARK: - 立体碰撞与摞放

    /// 低柜：110 × 62 × 42 厘米，顶面在 0.62 米，正好当"桌面"用。
    private var cupboard: RoomItemDefinition {
        guard let definition = RoomCatalog.definition(id: "mds.cupboard29") else {
            preconditionFailure("目录里缺 mds.cupboard29，摞放用例失去支点")
        }
        return definition
    }

    /// 小花瓶：13 × 23 × 13 厘米，放柜子顶面绰绰有余。
    private var vase: RoomItemDefinition {
        guard let definition = RoomCatalog.definition(id: "mds.vase2") else {
            preconditionFailure("目录里缺 mds.vase2")
        }
        return definition
    }

    func testStackableDefaultsFollowTheTopSurface() {
        XCTAssertTrue(cupboard.stackable, "有 62 厘米高的柜面，应该能承托东西")
        XCTAssertFalse(vase.stackable == false, "花瓶本身也有个小平顶，不拦着往上摞")
        guard let rug = RoomCatalog.definition(id: "rug.round") else {
            return XCTFail("目录里缺 rug.round")
        }
        XCTAssertFalse(rug.stackable, "2 厘米厚的地毯不能当桌面 —— 花瓶摞上去等于没摞")
    }

    func testVaseRestsOnCupboardTop() {
        let cupboardSpot = RoomPlacement(itemID: cupboard.id, x: 3.0, z: 2.0)
        let layout = RoomLayout(placements: [cupboardSpot])

        let placed = RoomRules.snapped(
            RoomPlacement(itemID: vase.id, x: 3.0, z: 2.0),
            definition: vase,
            in: layout
        )
        XCTAssertEqual(
            placed.elevation,
            cupboard.height,
            accuracy: 0.001,
            "花瓶该落在柜子顶面，而不是穿进柜子里"
        )

        var settled = layout
        settled.insert(placed)
        XCTAssertNil(
            RoomRules.issue(for: placed, definition: vase, in: settled, ignoring: placed.id),
            "上下贴着不算碰撞 —— 这正是「摞」和「挤」的区别"
        )
    }

    func testHalfwayOffTheEdgeFallsBackToTheFloor() {
        let cupboardSpot = RoomPlacement(itemID: cupboard.id, x: 3.0, z: 2.0)
        let layout = RoomLayout(placements: [cupboardSpot])

        // 往右偏 58 厘米：柜子半宽 0.55，花瓶半宽 0.065，已经悬空一截。
        let placed = RoomRules.snapped(
            RoomPlacement(itemID: vase.id, x: 3.58, z: 2.0),
            definition: vase,
            in: layout
        )
        XCTAssertEqual(placed.elevation, 0, accuracy: 0.001, "顶面兜不住就该掉回地面")

        var settled = layout
        settled.insert(placed)
        XCTAssertNotNil(
            RoomRules.issue(for: placed, definition: vase, in: settled, ignoring: placed.id),
            "掉回地面之后正好插进柜子里，必须报重叠"
        )
    }

    func testRugCannotHoldAVase() {
        guard let rug = RoomCatalog.definition(id: "rug.round") else {
            return XCTFail("目录里缺 rug.round")
        }
        let layout = RoomLayout(placements: [RoomPlacement(itemID: rug.id, x: 3.0, z: 2.5)])
        let placed = RoomRules.snapped(
            RoomPlacement(itemID: vase.id, x: 3.0, z: 2.5),
            definition: vase,
            in: layout
        )
        XCTAssertEqual(placed.elevation, 0, accuracy: 0.001, "地毯不承托任何东西")
    }

    func testFloorItemsStillCollideInThreeDimensions() {
        let first = RoomPlacement(itemID: cupboard.id, x: 3.0, z: 2.0)
        let layout = RoomLayout(placements: [first])
        let second = RoomPlacement(itemID: cupboard.id, x: 3.2, z: 2.0)
        XCTAssertNotNil(
            RoomRules.issue(for: second, definition: cupboard, in: layout),
            "两个柜子高度区间完全重合，还是得算挤在一起"
        )
    }

    func testHitTestPrefersTheStackedItem() {
        let cupboardSpot = RoomPlacement(itemID: cupboard.id, x: 3.0, z: 2.0)
        let vaseSpot = RoomPlacement(itemID: vase.id, x: 3.0, z: 2.0, elevation: cupboard.height)
        let layout = RoomLayout(placements: [cupboardSpot, vaseSpot])

        let hit = RoomRules.placement(at: (x: 3.0, z: 2.0), in: layout)
        XCTAssertEqual(hit?.id, vaseSpot.id, "点柜子顶上的花瓶，选中的必须是花瓶")
    }

    func testRemovingTheSupportDropsWhatWasOnIt() {
        let editor = RoomEditor(layout: RoomLayout())
        editor.beginEditing()
        XCTAssertTrue(editor.place(itemID: cupboard.id))
        guard let cupboardPlacement = editor.layout.first(itemID: cupboard.id) else {
            return XCTFail("柜子没摆上")
        }
        XCTAssertTrue(editor.place(itemID: vase.id))
        guard let vasePlacement = editor.layout.first(itemID: vase.id) else {
            return XCTFail("花瓶没摆上")
        }
        // 把花瓶挪到柜子正上方 —— 和真实拖拽一样，高度由支撑面决定。
        editor.beginDrag(id: vasePlacement.id, at: RoomPoint(x: vasePlacement.x, z: vasePlacement.z))
        editor.drag(to: RoomPoint(x: cupboardPlacement.x, z: cupboardPlacement.z))
        editor.endDrag()
        XCTAssertEqual(
            editor.layout.placement(id: vasePlacement.id)?.elevation ?? -1,
            cupboard.height,
            accuracy: 0.001,
            "拖到柜子上方应该停在柜面"
        )

        editor.select(cupboardPlacement.id)
        XCTAssertTrue(editor.deleteSelected())
        XCTAssertEqual(
            editor.layout.placement(id: vasePlacement.id)?.elevation ?? -1,
            0,
            accuracy: 0.001,
            "柜子没了，花瓶必须掉回地面，不能悬在半空"
        )

        // 一次撤销要把两件事一起还原：柜子回来，花瓶回到柜面。
        editor.undo()
        XCTAssertEqual(editor.layout.placement(id: cupboardPlacement.id)?.itemID, cupboard.id)
        XCTAssertEqual(
            editor.layout.placement(id: vasePlacement.id)?.elevation ?? -1,
            cupboard.height,
            accuracy: 0.001,
            "撤销要连同被带动的花瓶一起还原，否则会看到花瓶悬空"
        )
    }

    func testMovingTheSupportCarriesNothingButDropsOnRelease() {
        let editor = RoomEditor(layout: RoomLayout())
        editor.beginEditing()
        XCTAssertTrue(editor.place(itemID: cupboard.id))
        XCTAssertTrue(editor.place(itemID: vase.id))
        guard
            let cupboardPlacement = editor.layout.first(itemID: cupboard.id),
            let vasePlacement = editor.layout.first(itemID: vase.id)
        else {
            return XCTFail("家具没摆上")
        }
        editor.beginDrag(id: vasePlacement.id, at: RoomPoint(x: vasePlacement.x, z: vasePlacement.z))
        editor.drag(to: RoomPoint(x: cupboardPlacement.x, z: cupboardPlacement.z))
        editor.endDrag()
        let stacked = editor.layout.placement(id: vasePlacement.id)?.elevation ?? 0
        XCTAssertGreaterThan(stacked, 0.1, "先确认花瓶确实摞上去了")

        // 把柜子拖到房间另一头，花瓶留在原地 —— 支撑没了，必须落地。
        editor.beginDrag(id: cupboardPlacement.id, at: RoomPoint(x: cupboardPlacement.x, z: cupboardPlacement.z))
        editor.drag(to: RoomPoint(x: 1.2, z: 4.2))
        editor.endDrag()
        XCTAssertEqual(
            editor.layout.placement(id: vasePlacement.id)?.elevation ?? -1,
            0,
            accuracy: 0.001,
            "支撑被挪走，花瓶应该当场落地"
        )
    }

    // MARK: - 迁移

    func testMigrationMapsEveryLegacySlotToALegalPlacement() {
        var slots: [PlacedFurniture] = []
        for slot in FurnitureSlot.allCases {
            guard let item = HomeCatalog.items(for: slot).first else { continue }
            slots.append(PlacedFurniture(slot: slot, itemID: item.id))
        }

        let layout = RoomMigration.layout(from: slots)
        XCTAssertFalse(layout.isEmpty)

        for placement in layout.placements {
            guard let definition = RoomCatalog.definition(id: placement.itemID) else {
                XCTFail("迁移出了未知家具 \(placement.itemID)")
                continue
            }
            XCTAssertNil(
                RoomRules.issue(for: placement, definition: definition, in: layout, ignoring: placement.id),
                "迁移后的 \(placement.itemID) 违规，老玩家会看到一件摆不回去的家具"
            )
        }
    }

    func testMigrationSkipsTheFixedDesk() {
        let layout = RoomMigration.layout(from: [PlacedFurniture(slot: .desk, itemID: "desk.oak")])
        // 只有书桌时会退化成默认布局 —— 书桌是固定件，不进摆放层。
        XCTAssertEqual(
            layout.placements.map(\.itemID),
            RoomCatalog.starterLayout().placements.map(\.itemID),
            "只有书桌时应退化成默认布局"
        )
        XCTAssertFalse(layout.placements.contains { $0.itemID == "desk.oak" })
    }

    func testEmptyMigrationFallsBackToStarterLayout() {
        XCTAssertEqual(
            RoomMigration.layout(from: []).placements.map(\.itemID),
            RoomCatalog.starterLayout().placements.map(\.itemID),
            "空存档应退化成默认布局"
        )
    }
}
