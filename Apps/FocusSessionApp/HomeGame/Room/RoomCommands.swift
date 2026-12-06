import Foundation

/// 一条可撤销的房间操作。
///
/// 和 MDS 的 `ICommand{Execute, Undo, DestroyCommand}` 同构，只是把
/// "销毁资源"那一步去掉了 —— 这里撤销的是纯数据，没有要手动释放的东西。
/// 关键约定：**命令只存差分**，绝不存整份房间快照。存快照在 12 件家具时看不出问题，
/// 到 60 件时每次拖动都会拷一份数组，撤销栈会把内存吃穿。
protocol RoomCommand {
    var label: String { get }
    func apply(to layout: inout RoomLayout)
    func revert(to layout: inout RoomLayout)
}

struct PlaceRoomCommand: RoomCommand {
    let placement: RoomPlacement
    let label: String

    init(placement: RoomPlacement) {
        self.placement = placement
        label = "摆上\(RoomCatalog.displayName(for: placement.itemID))"
    }

    func apply(to layout: inout RoomLayout) {
        layout.insert(placement)
    }

    func revert(to layout: inout RoomLayout) {
        layout.remove(id: placement.id)
    }
}

struct DeleteRoomCommand: RoomCommand {
    let placement: RoomPlacement
    let label: String

    init(placement: RoomPlacement) {
        self.placement = placement
        label = "收起\(RoomCatalog.displayName(for: placement.itemID))"
    }

    func apply(to layout: inout RoomLayout) {
        layout.remove(id: placement.id)
    }

    func revert(to layout: inout RoomLayout) {
        layout.insert(placement)
    }
}

/// 移动 / 旋转 / 缩放 / 染色 / 镜像全部走这一条 —— 它们都只是"换一个 `RoomPlacement`"。
/// 拆成五条命令只会得到五个一模一样的实现。
///
/// 存的是**一组**前后值而不是一个：挪走柜子时，摞在它上面的花瓶会跟着掉下来，
/// 这两处改动必须是同一步撤销。拆成两条的话，玩家按一次撤销会看到花瓶悬在半空。
struct TransformRoomCommand: RoomCommand {
    let before: [RoomPlacement]
    let after: [RoomPlacement]
    let label: String

    init(before: RoomPlacement, after: RoomPlacement, label: String) {
        self.init(before: [before], after: [after], label: label)
    }

    init(before: [RoomPlacement], after: [RoomPlacement], label: String) {
        self.before = before
        self.after = after
        self.label = label
    }

    func apply(to layout: inout RoomLayout) {
        for placement in after {
            layout.replace(placement)
        }
    }

    func revert(to layout: inout RoomLayout) {
        for placement in before {
            layout.replace(placement)
        }
    }
}

/// 把几条命令捆成一步。目前只有"删除一件、上面摞的东西掉下来"用得到。
struct CompositeRoomCommand: RoomCommand {
    let commands: [any RoomCommand]
    let label: String

    func apply(to layout: inout RoomLayout) {
        for command in commands {
            command.apply(to: &layout)
        }
    }

    func revert(to layout: inout RoomLayout) {
        for command in commands.reversed() {
            command.revert(to: &layout)
        }
    }
}

/// 撤销栈。
///
/// 只保留最近 `limit` 条：装修时玩家会连续拖几十次，栈无限长没有意义，
/// 但也不能太短 —— 30 步刚好覆盖"摆完一整面墙又后悔"的量级。
final class RoomCommandStack {
    private(set) var undoStack: [RoomCommand] = []
    private(set) var redoStack: [RoomCommand] = []
    private let limit: Int

    init(limit: Int = 30) {
        self.limit = limit
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var undoLabel: String? { undoStack.last?.label }
    var redoLabel: String? { redoStack.last?.label }

    /// 记一条"已经生效"的命令。
    ///
    /// 拖动是边拖边改 `layout` 的，松手时改动早就发生了 —— 再 `apply` 一次会把它推得更远。
    /// 所以拖动结束走 `record`，其余操作走 `execute`。
    func record(_ command: RoomCommand) {
        undoStack.append(command)
        if undoStack.count > limit {
            undoStack.removeFirst(undoStack.count - limit)
        }
        redoStack.removeAll()
    }

    func execute(_ command: RoomCommand, on layout: inout RoomLayout) {
        command.apply(to: &layout)
        undoStack.append(command)
        if undoStack.count > limit {
            undoStack.removeFirst(undoStack.count - limit)
        }
        redoStack.removeAll()
    }

    func undo(on layout: inout RoomLayout) -> String? {
        guard let command = undoStack.popLast() else { return nil }
        command.revert(to: &layout)
        redoStack.append(command)
        return command.label
    }

    func redo(on layout: inout RoomLayout) -> String? {
        guard let command = redoStack.popLast() else { return nil }
        command.apply(to: &layout)
        undoStack.append(command)
        return command.label
    }

    /// 换存档 / 换房间时清空，避免把上一局的命令重放到新数据上。
    func reset() {
        undoStack.removeAll()
        redoStack.removeAll()
    }
}
