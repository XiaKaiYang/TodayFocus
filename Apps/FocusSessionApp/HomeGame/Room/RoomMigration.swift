import Foundation

/// 旧存档（schemaVersion 1）到自由摆放布局的迁移。
///
/// v1 的模型是"11 个槽位各放一件"，家具只有 `slot + itemID`，没有坐标。
/// 直接丢掉会让老玩家一进游戏发现自己买的家具全没了，所以给每个槽位补一个
/// **和重构前 3D 房间一致的默认落点**：迁移完第一眼看到的就是他熟悉的那间屋子。
enum RoomMigration {
    /// 槽位 → 默认变换。数字取自重构前 `HomeSceneKitView` 里写死的世界坐标，
    /// 但**互相之间重新拉开过**：v1 的槽位只有"第几格"，没有坐标，
    /// 原来写死的落地灯/窗边坐垫和床是压在一起的（3D 里靠渲染顺序糊过去），
    /// 到了有碰撞的自由摆放里必须分开，否则迁移完一进装修模式就是三件红框。
    static func defaultTransform(for slot: FurnitureSlot) -> (x: Double, z: Double, rotation: Double, elevation: Double)? {
        switch slot {
        case .desk:
            // 书桌是固定件，不进摆放层。
            return nil
        case .bed: return (5.45, 1.40, 0, 0)
        case .bookshelf: return (0.42, 1.66, 90, 0)
        case .rug: return (3.60, 3.30, 0, 0)
        case .plant: return (2.20, 4.55, 0, 0)
        case .lamp: return (5.75, 3.95, 0, 0)
        case .windowSeat: return (2.40, 2.35, 0, 0)
        case .hearthPot: return (0.90, 3.60, 0, 0)
        case .wallArt: return (2.00, RoomMetrics.wallInset, 0, 1.80)
        case .wallShelf: return (RoomMetrics.wallInset, 3.00, 90, 1.85)
        case .wallClock: return (5.60, RoomMetrics.wallInset, 0, 2.35)
        }
    }

    static func layout(from slots: [PlacedFurniture]) -> RoomLayout {
        var placements: [RoomPlacement] = []
        var used: Set<FurnitureSlot> = []

        for entry in slots {
            // v1 一个槽位只会有一件，重复条目按第一次的算。
            guard !used.contains(entry.slot) else { continue }
            used.insert(entry.slot)
            guard
                let transform = defaultTransform(for: entry.slot),
                let definition = RoomCatalog.definition(id: entry.itemID)
            else {
                continue
            }

            var placement = RoomCatalog.legalize(
                RoomPlacement(
                    itemID: entry.itemID,
                    x: transform.x,
                    z: transform.z,
                    rotation: transform.rotation,
                    elevation: transform.elevation
                )
            )

            // 兜底：作者摆位以后要是又撞上了，就自动挪到第一个空位。
            // 迁移的唯一硬要求是"老玩家不会看到一间摆不回去的屋子"，
            // 位置可以变，合法性不能破。
            let partial = RoomLayout(placements: placements)
            if RoomRules.issue(for: placement, definition: definition, in: partial, ignoring: placement.id) != nil {
                let spot = RoomCatalog.suggestedSpot(for: definition, in: partial)
                placement = RoomCatalog.legalize(
                    RoomPlacement(
                        itemID: entry.itemID,
                        x: spot.x,
                        z: spot.z,
                        rotation: spot.rotation,
                        elevation: spot.elevation
                    )
                )
            }

            placements.append(placement)
        }

        // 老存档里一件家具都没有（比如刚建档）时给一套默认布局，
        // 否则玩家会面对一间空屋子。
        if placements.isEmpty {
            return RoomCatalog.starterLayout()
        }
        return RoomLayout(placements: placements)
    }
}
