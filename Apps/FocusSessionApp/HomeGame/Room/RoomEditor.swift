import Combine
import Foundation

/// 房间坐标里的一个点。3D 视图算出来的拖拽落点用它传进来。
struct RoomPoint: Equatable, Sendable {
    var x: Double
    var y: Double
    var z: Double

    init(x: Double, y: Double = 0, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }
}

/// 装修模式的全部交互状态。
///
/// 这一层刻意不碰 SceneKit：它只认识 `RoomLayout` 和"一个点"。
/// 于是"拖动是否合法"可以在没有渲染器的情况下单测，
/// 而渲染器只需要做两件事 —— 把屏幕点投到房间平面、把 `layout` 画出来。
@MainActor
final class RoomEditor: ObservableObject {
    @Published private(set) var layout: RoomLayout
    @Published private(set) var selectedID: UUID?
    @Published private(set) var issue: RoomPlacementIssue?
    @Published private(set) var isEditing = false
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    @Published private(set) var undoLabel: String?
    @Published private(set) var redoLabel: String?

    /// 布局每次变化（拖动中也会）都会回调，渲染器靠它做实时预览。
    var onLayoutChanged: ((RoomLayout) -> Void)?
    /// 一次操作**提交**后回调，ViewModel 靠它落盘。拖动过程中不会触发。
    var onCommit: ((RoomLayout, String) -> Void)?

    private var stack = RoomCommandStack()
    private var dragOrigin: RoomPlacement?
    private var dragGrabOffset: (x: Double, y: Double, z: Double) = (0, 0, 0)
    private var isDragging = false
    /// 拖动开始时全屋的快照。松手时靠它算出「这一拖到底改动了哪几件」——
    /// 不只是被拖的那件，还包括被带动着掉下来的、被踩上去的。
    private var dragSnapshot: [UUID: RoomPlacement] = [:]

    init(layout: RoomLayout = RoomCatalog.starterLayout()) {
        var initial = layout
        Self.settlePlacements(&initial)
        self.layout = initial
    }

    // MARK: - 生命周期

    func beginEditing() {
        guard !isEditing else { return }
        isEditing = true
        issue = nil
    }

    func endEditing() {
        isEditing = false
        selectedID = nil
        dragOrigin = nil
        isDragging = false
        issue = nil
    }

    /// 从存档装载。会清空撤销栈 —— 上一局的命令不能重放到这一局的家具上。
    func load(_ layout: RoomLayout) {
        var settled = layout
        Self.settlePlacements(&settled)
        self.layout = settled
        selectedID = nil
        dragOrigin = nil
        isDragging = false
        issue = nil
        stack.reset()
        refreshStackState()
        onLayoutChanged?(settled)
    }

    // MARK: - 选中

    func select(_ id: UUID?) {
        selectedID = id
        if id == nil {
            issue = nil
        }
    }

    func select(at point: RoomPoint) {
        let hit = RoomRules.placement(at: (x: point.x, z: point.z), in: layout)
        select(hit?.id)
    }

    var selectedPlacement: RoomPlacement? {
        guard let selectedID else { return nil }
        return layout.placement(id: selectedID)
    }

    var selectedDefinition: RoomItemDefinition? {
        guard let selectedPlacement else { return nil }
        return RoomCatalog.definition(id: selectedPlacement.itemID)
    }

    // MARK: - 摆放

    @discardableResult
    func place(itemID: String) -> Bool {
        guard let definition = RoomCatalog.definition(id: itemID) else { return false }

        let spot = RoomCatalog.suggestedSpot(for: definition, in: layout)
        var candidate = RoomPlacement(
            itemID: itemID,
            x: spot.x,
            z: spot.z,
            rotation: spot.rotation,
            elevation: spot.elevation
        )
        candidate = RoomRules.snapped(candidate, definition: definition, in: layout)

        // 出生点被占满时，允许"先叠上去"，玩家自己拖开 —— 但不许出界。
        if case .outOfBounds = RoomRules.issue(for: candidate, definition: definition, in: layout) {
            issue = .outOfBounds
            return false
        }

        stack.execute(PlaceRoomCommand(placement: candidate), on: &layout)
        selectedID = candidate.id
        issue = nil
        refreshStackState()
        onLayoutChanged?(layout)
        onCommit?(layout, "摆上\(RoomCatalog.displayName(for: itemID))")
        return true
    }

    // MARK: - 拖动

    /// 开始拖。返回是否真的抓到了东西。
    @discardableResult
    func beginDrag(at point: RoomPoint) -> Bool {
        guard isEditing else { return false }
        guard let hit = RoomRules.placement(at: (x: point.x, z: point.z), in: layout) else {
            select(nil)
            return false
        }
        return beginDrag(id: hit.id, at: point)
    }

    /// 指定 id 开始拖。
    ///
    /// 挂墙家具必须走这一条：它不在"房间平面"上，靠平面命中测试永远选不中，
    /// 只能由渲染器先用 SceneKit 的 hitTest 抓到节点，再把 id 交进来。
    @discardableResult
    func beginDrag(id: UUID, at point: RoomPoint) -> Bool {
        guard isEditing, let placement = layout.placement(id: id) else { return false }
        select(id)
        dragOrigin = placement
        dragGrabOffset = (
            x: placement.x - point.x,
            y: placement.elevation - point.y,
            z: placement.z - point.z
        )
        dragSnapshot = Dictionary(uniqueKeysWithValues: layout.placements.map { ($0.id, $0) })
        isDragging = true
        issue = nil
        return true
    }

    /// 拖动中。这里**不做校验拦截**，只把非法状态标红 ——
    /// 让家具跟着手走、松手才回弹，比"拖不动"的手感好得多（MDS 也是这么做的）。
    func drag(to point: RoomPoint) {
        guard isDragging, let origin = dragOrigin else { return }
        guard let definition = RoomCatalog.definition(id: origin.itemID) else { return }

        var candidate = origin
        if definition.surface == .wall {
            let side = RoomRules.wallSide(for: origin, definition: definition)
            switch side {
            case .back:
                candidate.x = point.x + dragGrabOffset.x
                candidate.elevation = point.y + dragGrabOffset.y
            case .left:
                candidate.z = point.z + dragGrabOffset.z
                candidate.elevation = point.y + dragGrabOffset.y
            }
            candidate.elevation = min(
                max(candidate.elevation, RoomMetrics.wallMinElevation),
                RoomMetrics.wallMaxElevation
            )
            candidate.z = side == .back ? RoomMetrics.wallInset : candidate.z
            candidate.x = side == .left ? RoomMetrics.wallInset : candidate.x
        } else {
            candidate.x = point.x + dragGrabOffset.x
            candidate.z = point.z + dragGrabOffset.z
        }

        candidate = RoomRules.snapped(candidate, definition: definition, in: layout)
        layout.replace(candidate)
        // 被拖的那件挪开了，原来摞在它上面的东西就没了支撑 —— 让它当场掉下来，
        // 而不是等松手。玩家拖柜子时能立刻看见花瓶跟着落地。
        settle(&layout)

        let settled = layout.placement(id: candidate.id) ?? candidate
        issue = RoomRules.issue(for: settled, definition: definition, in: layout, ignoring: settled.id)
        onLayoutChanged?(layout)
    }

    /// 松手。非法就弹回起点，合法就压一条命令进撤销栈。
    func endDrag() {
        guard isDragging, let origin = dragOrigin else { return }
        isDragging = false
        dragOrigin = nil
        let snapshot = dragSnapshot
        dragSnapshot = [:]

        guard layout.placement(id: origin.id) != nil else { return }
        if issue != nil {
            // 整屋回滚，不只回滚被拖的那件：连带掉下来的也得复位。
            for (id, before) in snapshot {
                layout.replace(before)
            }
            issue = nil
            onLayoutChanged?(layout)
            return
        }

        let diff = changed(from: Array(snapshot.values), to: layout)
        guard !diff.before.isEmpty else { return }

        // 拖动过程已经改过 layout，这里只补命令，不再重复 apply。
        let command = TransformRoomCommand(
            before: diff.before,
            after: diff.after,
            label: "挪动\(RoomCatalog.displayName(for: origin.itemID))"
        )
        stack.record(command)
        refreshStackState()
        onCommit?(layout, command.label)
    }

    // MARK: - 旋转 / 删除 / 复制 / 染色

    @discardableResult
    func rotateSelected(by degrees: Double) -> Bool {
        guard
            let placement = selectedPlacement,
            let definition = selectedDefinition
        else { return false }
        var candidate = placement
        candidate.rotation = RoomRules.normalizedDegrees(placement.rotation + degrees)
        candidate = RoomRules.snapped(candidate, definition: definition, in: layout)
        return commitTransform(from: placement, to: candidate, label: "转动\(RoomCatalog.displayName(for: placement.itemID))")
    }

    @discardableResult
    func deleteSelected() -> Bool {
        guard let placement = selectedPlacement else { return false }
        let label = "收起\(RoomCatalog.displayName(for: placement.itemID))"
        let snapshot = layout.placements

        var working = layout
        working.remove(id: placement.id)
        settle(&working)
        let diff = changed(from: snapshot, to: working)

        // 删掉的东西上面如果摞着别的，那些会跟着落地 —— 得和删除算同一步，
        // 否则撤销一次会看到花瓶悬在半空。
        let removal = DeleteRoomCommand(placement: placement)
        let command: any RoomCommand = diff.before.isEmpty
            ? removal
            : CompositeRoomCommand(
                commands: [
                    removal,
                    TransformRoomCommand(before: diff.before, after: diff.after, label: label)
                ],
                label: label
            )
        stack.execute(command, on: &layout)

        selectedID = nil
        issue = nil
        refreshStackState()
        onLayoutChanged?(layout)
        onCommit?(layout, label)
        return true
    }

    @discardableResult
    func duplicateSelected() -> Bool {
        guard let placement = selectedPlacement, let definition = selectedDefinition else { return false }
        var copy = placement
        copy.id = UUID()
        copy.x += definition.width * 0.6
        copy = RoomRules.snapped(copy, definition: definition, in: layout)
        if let problem = RoomRules.issue(for: copy, definition: definition, in: layout) {
            issue = problem
            return false
        }
        stack.execute(PlaceRoomCommand(placement: copy), on: &layout)
        selectedID = copy.id
        refreshStackState()
        onLayoutChanged?(layout)
        onCommit?(layout, "复制\(RoomCatalog.displayName(for: placement.itemID))")
        return true
    }

    @discardableResult
    func recolorSelected(hex: String?) -> Bool {
        guard let placement = selectedPlacement, let definition = selectedDefinition, definition.colorable else {
            return false
        }
        var candidate = placement
        candidate.colorHex = hex
        return commitTransform(from: placement, to: candidate, label: "给\(RoomCatalog.displayName(for: placement.itemID))换色")
    }

    @discardableResult
    func mirrorSelected() -> Bool {
        guard let placement = selectedPlacement, let definition = selectedDefinition, definition.mirrorable else {
            return false
        }
        var candidate = placement
        candidate.mirrored.toggle()
        return commitTransform(from: placement, to: candidate, label: "翻转\(RoomCatalog.displayName(for: placement.itemID))")
    }

    private func commitTransform(from before: RoomPlacement, to after: RoomPlacement, label: String) -> Bool {
        guard before != after else { return false }
        let snapshot = layout.placements

        // 转个方向可能让原来踩着柜面的东西不再被兜住（占地框变了），
        // 所以这里也走一遍 settle，改动一并记进同一条命令。
        var working = layout
        working.replace(after)
        settle(&working)
        let diff = changed(from: snapshot, to: working)
        guard !diff.before.isEmpty else { return false }

        let command = TransformRoomCommand(before: diff.before, after: diff.after, label: label)
        stack.execute(command, on: &layout)
        refreshStackState()
        onLayoutChanged?(layout)
        onCommit?(layout, label)
        return true
    }

    // MARK: - 整理

    /// 一键把家具摆回设计坐标。
    ///
    /// 走撤销栈，所以整理完后悔了按一下撤销就回到原样 —— 不做成"不可撤销的重置"，
    /// 否则玩家不敢点。
    @discardableResult
    func tidyUp() -> Bool {
        let snapshot = layout.placements
        let tidy = RoomCatalog.tidyLayout(preserving: layout)
        let diff = changed(from: snapshot, to: tidy)
        guard !diff.before.isEmpty else { return false }

        let command = TransformRoomCommand(
            before: diff.before,
            after: diff.after,
            label: "整理房间"
        )
        stack.execute(command, on: &layout)
        selectedID = nil
        issue = nil
        refreshStackState()
        onLayoutChanged?(layout)
        onCommit?(layout, command.label)
        return true
    }

    // MARK: - 支撑

    /// 把全屋落地件重新落一遍。
    ///
    /// 挪走或删掉一件家具后，原来摞在它上面的东西会悬在半空 —— 支撑没了，
    /// 但 `elevation` 还是老值。这里按「从低到高」重算：低的先定下来，
    /// 高的才有东西可踩。
    ///
    /// 只动 `elevation`，不动 x/z：玩家的摆位不该被自动挪走。
    private func settle(_ layout: inout RoomLayout) {
        Self.settlePlacements(&layout)
    }

    static func settlePlacements(_ layout: inout RoomLayout) {
        let ordered = layout.placements
            .filter { RoomCatalog.definition(id: $0.itemID)?.surface == .floor }
            .sorted { $0.elevation < $1.elevation }
        for placement in ordered {
            guard let definition = RoomCatalog.definition(id: placement.itemID) else { continue }
            let resting = RoomRules.restingElevation(
                for: placement,
                definition: definition,
                in: layout
            )
            guard abs(placement.elevation - resting) > 0.0005 else { continue }
            var copy = placement
            copy.elevation = resting
            layout.replace(copy)
        }
    }

    /// 和快照比，哪几件变了。
    private func changed(
        from snapshot: [RoomPlacement],
        to layout: RoomLayout
    ) -> (before: [RoomPlacement], after: [RoomPlacement]) {
        var lookup: [UUID: RoomPlacement] = [:]
        lookup.reserveCapacity(snapshot.count)
        for placement in snapshot {
            lookup[placement.id] = placement
        }
        var before: [RoomPlacement] = []
        var after: [RoomPlacement] = []
        for placement in layout.placements {
            guard let old = lookup[placement.id], old != placement else { continue }
            before.append(old)
            after.append(placement)
        }
        return (before, after)
    }

    // MARK: - 撤销

    func undo() {
        guard let label = stack.undo(on: &layout) else { return }
        if let selectedID, layout.placement(id: selectedID) == nil {
            self.selectedID = nil
        }
        issue = nil
        refreshStackState()
        onLayoutChanged?(layout)
        onCommit?(layout, "撤销：\(label)")
    }

    func redo() {
        guard let label = stack.redo(on: &layout) else { return }
        if let selectedID, layout.placement(id: selectedID) == nil {
            self.selectedID = nil
        }
        issue = nil
        refreshStackState()
        onLayoutChanged?(layout)
        onCommit?(layout, "重做：\(label)")
    }

    private func refreshStackState() {
        canUndo = stack.canUndo
        canRedo = stack.canRedo
        undoLabel = stack.undoLabel
        redoLabel = stack.redoLabel
    }
}
