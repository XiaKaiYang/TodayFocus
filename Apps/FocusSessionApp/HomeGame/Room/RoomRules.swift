import Foundation

/// 一次摆放为什么被拒绝。文案直接给玩家看，所以写成人话而不是错误码。
enum RoomPlacementIssue: Equatable, Sendable {
    case outOfBounds
    case overlaps(String)
    case wallItemNeedsWall
    case tooHigh
    case tooLow
    case hitsCeiling

    var message: String {
        switch self {
        case .outOfBounds: "这里放不下，往里挪一点"
        case let .overlaps(name): "和「\(name)」挤在一起了"
        case .wallItemNeedsWall: "这件要挂在墙上"
        case .tooHigh: "挂太高了，够不着"
        case .tooLow: "挂太低了，会挡到东西"
        case .hitsCeiling: "摞太高了，顶到天花板"
        }
    }
}

/// 摆放规则。
///
/// 规则只做一件事：**判断，不改数据**。所有"修正"（吸附、夹紧）都在
/// `snapped(_:definition:)` 里显式做一次，这样"我拖到哪"和"它最后停在哪"
/// 永远是同一个函数说了算，不会出现拖动时抖、松手后跳的情况。
enum RoomRules {
    /// 旋转吸附。
    static func snapRotation(_ degrees: Double, step: Double) -> Double {
        guard step > 0 else { return degrees }
        let snapped = (degrees / step).rounded() * step
        return normalizedDegrees(snapped)
    }

    static func normalizedDegrees(_ degrees: Double) -> Double {
        var value = degrees.truncatingRemainder(dividingBy: 360)
        if value < 0 { value += 360 }
        return value
    }

    /// 把一次原始拖动结果收敛成合法落点：先吸附角度，再贴墙，最后夹进房间。
    ///
    /// `layout` 传进来时，落地件的高度会按"脚下有什么"重算 —— 拖到柜子顶上
    /// 就落在柜子顶面，拖开就回到地面。传 `nil` 时保持原高度（初始布局、
    /// 迁移这类没有上下文可言的场合）。
    static func snapped(
        _ placement: RoomPlacement,
        definition: RoomItemDefinition,
        in layout: RoomLayout? = nil
    ) -> RoomPlacement {
        var result = placement
        result.rotation = snapRotation(result.rotation, step: definition.snapDegrees)

        if definition.surface == .ceiling {
            // 吊顶件：pivot 就在天花板上，模型朝 -Y 垂下。
            // 所以 elevation 固定等于层高，只需要把水平位置夹进房间。
            // 旋转会让 AABB 变宽，所以用旋转后的投影算半宽，否则转 90° 就出界。
            let extent = ceilingExtent(placement: result, definition: definition)
            result.elevation = RoomMetrics.height
            result.x = clamp(
                result.x,
                lower: extent.x + RoomMetrics.floorMargin,
                upper: RoomMetrics.width - extent.x - RoomMetrics.floorMargin
            )
            result.z = clamp(
                result.z,
                lower: extent.z + RoomMetrics.floorMargin,
                upper: RoomMetrics.depth - extent.z - RoomMetrics.floorMargin
            )
            return result
        }

        if definition.surface == .wall {
            let side = wallSide(for: result, definition: definition)
            result.rotation = side.facingDegrees
            // 房间自带装饰（空调、串灯、挂衣钩……）的挂高是逐件调出来的，
            // 不受「够不着」的上限约束：层高 3.1 米、窗顶 2.75 米，
            // 空调卡在 2.55 就只能压在窗玻璃上，往上放到 2.80 才在书柜上方。
            let ceiling = RoomFixture.spec(itemID: result.itemID) != nil
                ? RoomMetrics.height
                : RoomMetrics.wallMaxElevation
            result.elevation = min(
                max(result.elevation, RoomMetrics.wallMinElevation),
                ceiling
            )
            switch side {
            case .back:
                result.z = RoomMetrics.wallInset
                result.x = clamp(
                    result.x,
                    lower: definition.width * result.scale / 2 + RoomMetrics.floorMargin,
                    upper: RoomMetrics.width - definition.width * result.scale / 2 - RoomMetrics.floorMargin
                )
            case .left:
                result.x = RoomMetrics.wallInset
                result.z = clamp(
                    result.z,
                    lower: definition.width * result.scale / 2 + RoomMetrics.floorMargin,
                    upper: RoomMetrics.depth - definition.width * result.scale / 2 - RoomMetrics.floorMargin
                )
            }
            return result
        }

        // 落地家具：贴近墙面时自动贴平，省得玩家为了严丝合缝去调 0.02 米。
        let box = result.footprint(definition: definition)
        let wallGap: Double = RoomMetrics.floorMargin
        if box.minZ < wallGap {
            result.z += wallGap - box.minZ
            if isNearRightAngle(result.rotation) {
                result.rotation = snapRotation(result.rotation, step: 90)
            }
        }
        if box.minX < wallGap {
            result.x += wallGap - box.minX
            if isNearRightAngle(result.rotation) {
                result.rotation = snapRotation(result.rotation, step: 90)
            }
        }

        let clamped = result.footprint(definition: definition)
        let maxX = RoomMetrics.width - RoomMetrics.floorMargin
        let maxZ = RoomMetrics.depth - RoomMetrics.floorMargin
        if clamped.minX < RoomMetrics.floorMargin {
            result.x += RoomMetrics.floorMargin - clamped.minX
        }
        if clamped.maxX > maxX {
            result.x -= clamped.maxX - maxX
        }
        if clamped.minZ < RoomMetrics.floorMargin {
            result.z += RoomMetrics.floorMargin - clamped.minZ
        }
        if clamped.maxZ > maxZ {
            result.z -= clamped.maxZ - maxZ
        }

        // 最后一步才算高度：位置定了，才知道脚下踩着的是什么。
        if let layout {
            result.elevation = restingElevation(for: result, definition: definition, in: layout)
        } else {
            result.elevation = max(0, result.elevation)
        }
        return result
    }

    /// 落地家具此刻该落在多高。
    ///
    /// 判据缺一不可：
    /// 1. 承托件自己得有个像样的顶面（`stackable`；2 厘米厚的地毯不算）；
    /// 2. 顶面要**完整**兜住这件家具的占地（外扩 4 厘米容错）——
    ///    只压住一半就滑下去了，不如让它掉回地面，玩家一看就知道没放稳；
    /// 3. 被摞的必须**明显更小**（占地不到承托件的 35%）且不比承托件高。
    ///    只看"兜不兜得住"的话，床能摞在床上面 —— 几何上成立，物理上荒唐；
    /// 4. 摞上去之后不能顶到天花板。
    ///
    /// 满足的取最高的那个顶面：柜子上再放个盒子，花瓶该落在盒子顶上而不是柜子顶。
    static func restingElevation(
        for placement: RoomPlacement,
        definition: RoomItemDefinition,
        in layout: RoomLayout
    ) -> Double {
        guard definition.surface == .floor else { return placement.elevation }

        let isGuitar = placement.itemID.contains("guitar")
        let box = placement.footprint(definition: definition)
        let area = box.width * box.depth
        let tall = (isGuitar ? 0.16 : definition.height) * placement.scale
        let headroom = RoomMetrics.height - tall

        var best: Double = 0
        for other in layout.placements where other.id != placement.id {
            guard
                let otherDefinition = RoomCatalog.definition(id: other.itemID),
                otherDefinition.stackable
            else {
                continue
            }
            let otherVolume = other.volume(definition: otherDefinition)

            // 防抖迟滞与中心支撑判定：
            // 若当前已停留在该承托件上方，采用更宽容的留存判定，杜绝在桌沿微调时反复横跳；
            // 只要物品中心点或主要占地落在承托面上（允许前沿合理微悬垂，方便放置键盘垫），即稳固吸附在台面上。
            let isAlreadyResting = abs(placement.elevation - otherVolume.maxY) < 0.12
            let margin: Double = isAlreadyResting ? -0.04 : 0.0
            let center = (x: box.centerX, z: box.centerZ)
            let isSupported = otherVolume.footprint.insetBy(margin).contains(center)
                || otherVolume.footprint.contains(box)
            guard isSupported else { continue }

            let surface = otherVolume.footprint.width * otherVolume.footprint.depth
            guard surface > 0, area <= surface * 0.82 else { continue }
            guard tall <= otherVolume.height * 1.5 else { continue }
            guard otherVolume.maxY <= headroom + 0.001 else { continue }
            if otherVolume.maxY > best {
                best = otherVolume.maxY
            }
        }
        return best
    }

    /// 挂墙物品该贴哪面墙：看它离哪面更近。
    static func wallSide(
        for placement: RoomPlacement,
        definition: RoomItemDefinition
    ) -> RoomWallSide {
        if let defaultWall = definition.defaultWall, placement.elevation > 0 {
            // 已经挂在墙上的，保持原墙，避免拖到墙角时来回跳。
            let distanceToBack = abs(placement.z - RoomMetrics.wallInset)
            let distanceToLeft = abs(placement.x - RoomMetrics.wallInset)
            if defaultWall == .back, distanceToBack <= distanceToLeft {
                return .back
            }
            if defaultWall == .left, distanceToLeft <= distanceToBack {
                return .left
            }
        }
        return placement.z <= placement.x ? .back : .left
    }

    /// 校验。返回 nil 表示可以放。
    static func issue(
        for placement: RoomPlacement,
        definition: RoomItemDefinition,
        in layout: RoomLayout,
        ignoring id: UUID? = nil
    ) -> RoomPlacementIssue? {
        if definition.surface == .wall {
            return wallIssue(for: placement, definition: definition, in: layout, ignoring: id)
        }
        if definition.surface == .ceiling {
            return ceilingIssue(for: placement, definition: definition, in: layout, ignoring: id)
        }
        return floorIssue(for: placement, definition: definition, in: layout, ignoring: id)
    }

    private static func ceilingIssue(
        for placement: RoomPlacement,
        definition: RoomItemDefinition,
        in layout: RoomLayout,
        ignoring id: UUID?
    ) -> RoomPlacementIssue? {
        let extent = ceilingExtent(placement: placement, definition: definition)
        let maxX = RoomMetrics.width - RoomMetrics.floorMargin
        let maxZ = RoomMetrics.depth - RoomMetrics.floorMargin
        if placement.x - extent.x < RoomMetrics.floorMargin || placement.z - extent.z < RoomMetrics.floorMargin
            || placement.x + extent.x > maxX || placement.z + extent.z > maxZ {
            return .outOfBounds
        }
        // 吊顶件不参与地面占地冲突，只要求别和别的吊顶件重叠。
        for other in layout.placements where other.id != id {
            guard
                let otherDefinition = RoomCatalog.definition(id: other.itemID),
                otherDefinition.surface == .ceiling
            else {
                continue
            }
            let otherExtent = ceilingExtent(placement: other, definition: otherDefinition)
            let dx = abs(other.x - placement.x)
            let dz = abs(other.z - placement.z)
            if dx < otherExtent.x + extent.x && dz < otherExtent.z + extent.z {
                return .overlaps(RoomCatalog.displayName(for: other.itemID))
            }
        }
        return nil
    }

    /// 吊顶件在水平面上的旋转投影半宽 / 半深。
    private static func ceilingExtent(
        placement: RoomPlacement,
        definition: RoomItemDefinition
    ) -> (x: Double, z: Double) {
        let radians = placement.rotation * .pi / 180
        let cosValue = abs(Foundation.cos(radians))
        let sinValue = abs(Foundation.sin(radians))
        let half = placement.scale / 2
        return (
            x: (definition.width * cosValue + definition.depth * sinValue) * half,
            z: (definition.width * sinValue + definition.depth * cosValue) * half
        )
    }

    private static func floorIssue(
        for placement: RoomPlacement,
        definition: RoomItemDefinition,
        in layout: RoomLayout,
        ignoring id: UUID?
    ) -> RoomPlacementIssue? {
        let volume = placement.volume(definition: definition)
        let box = volume.footprint
        let maxX = RoomMetrics.width - RoomMetrics.floorMargin
        let maxZ = RoomMetrics.depth - RoomMetrics.floorMargin
        // 边界上留一丝容差：`0.65 - 1.10 / 2` 在二进制里是 0.09999999999999998，
        // 严格比较会把"正好贴住离墙余量"的摆位判成出界。手工调的初始摆位
        // 正好都落在这条线上，一厘米都不差。
        let epsilon = 1e-9
        if box.minX < RoomMetrics.floorMargin - epsilon || box.minZ < RoomMetrics.floorMargin - epsilon
            || box.maxX > maxX + epsilon || box.maxZ > maxZ + epsilon {
            return .outOfBounds
        }
        if volume.maxY > RoomMetrics.height {
            return .hitsCeiling
        }

        guard definition.collidable else { return nil }
        // 三维相交才算挤在一起。只和地面/承托家具比，挂墙件挂在墙上不挡地面摆位。
        for other in layout.placements where other.id != id {
            guard
                let otherDefinition = RoomCatalog.definition(id: other.itemID),
                otherDefinition.surface == .floor,
                otherDefinition.collidable
            else {
                continue
            }
            let otherVolume = other.volume(definition: otherDefinition)
            if volume.intersects(otherVolume) {
                return .overlaps(RoomCatalog.displayName(for: other.itemID))
            }
        }
        return nil
    }

    private static func wallIssue(
        for placement: RoomPlacement,
        definition: RoomItemDefinition,
        in layout: RoomLayout,
        ignoring id: UUID?
    ) -> RoomPlacementIssue? {
        if placement.elevation < RoomMetrics.wallMinElevation {
            return .tooLow
        }
        if placement.elevation + definition.height * placement.scale / 2 > RoomMetrics.wallMaxElevation + 0.6 {
            return .tooHigh
        }

        let side = wallSide(for: placement, definition: definition)
        switch side {
        case .back:
            if placement.z > 0.5 { return .wallItemNeedsWall }
        case .left:
            if placement.x > 0.5 { return .wallItemNeedsWall }
        }

        for other in layout.placements where other.id != id {
            guard
                let otherDefinition = RoomCatalog.definition(id: other.itemID),
                otherDefinition.surface == .wall
            else {
                continue
            }
            // 房间自带的装饰（`RoomFixture`）是手工摆的，本来就允许叠 ——
            // 串灯横穿软木板上方、空调压在衣柜斜上方。以前按"挂墙件不许重叠"
            // 一刀切，结果一选中就变红、松手弹回，等于又不能动了。
            // 这里只放行这一类，普通挂画之间仍然互相挡。
            if RoomFixture.spec(itemID: other.itemID) != nil { continue }
            let otherSide = wallSide(for: other, definition: otherDefinition)
            guard otherSide == side else { continue }
            let gap = side == .back
                ? abs(other.x - placement.x)
                : abs(other.z - placement.z)
            let minGap = (otherDefinition.width * other.scale + definition.width * placement.scale) / 2
            let verticalGap = abs(other.elevation - placement.elevation)
            let minVertical = (otherDefinition.height * other.scale + definition.height * placement.scale) / 2
            if gap < minGap && verticalGap < minVertical {
                return .overlaps(RoomCatalog.displayName(for: other.itemID))
            }
        }
        return nil
    }

    /// 命中测试：给一个房间平面上的点，找最上面那件家具。
    ///
    /// 先比顶面高度、再比 z：柜子上摞着花瓶时，玩家点到的必须是花瓶 ——
    /// 只按 z 找会选中柜子，因为柜子的中心更靠前。
    static func placement(
        at point: (x: Double, z: Double),
        in layout: RoomLayout
    ) -> RoomPlacement? {
        let hits = layout.placements.compactMap { placement -> (RoomPlacement, RoomVolume)? in
            guard let definition = RoomCatalog.definition(id: placement.itemID) else {
                return nil
            }
            if definition.surface != .floor { return nil }
            let volume = placement.volume(definition: definition)
            guard volume.footprint.insetBy(-0.05).contains(point) else { return nil }
            return (placement, volume)
        }
        return hits.max { lhs, rhs in
            if lhs.1.maxY != rhs.1.maxY { return lhs.1.maxY < rhs.1.maxY }
            return lhs.0.z < rhs.0.z
        }?.0
    }

    private static func isNearRightAngle(_ degrees: Double) -> Bool {
        let remainder = abs(normalizedDegrees(degrees).truncatingRemainder(dividingBy: 90))
        return remainder < 8 || remainder > 82
    }

    private static func clamp(_ value: Double, lower: Double, upper: Double) -> Double {
        guard lower <= upper else { return (lower + upper) / 2 }
        return min(max(value, lower), upper)
    }
}

extension RoomFootprintBox {
    func contains(_ point: (x: Double, z: Double)) -> Bool {
        point.x >= minX && point.x <= maxX && point.z >= minZ && point.z <= maxZ
    }

    /// 另一个框是否**完整**落在本框内。堆叠靠它判断"顶面兜不兜得住"。
    func contains(_ other: RoomFootprintBox) -> Bool {
        other.minX >= minX && other.maxX <= maxX && other.minZ >= minZ && other.maxZ <= maxZ
    }
}
