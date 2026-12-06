import Foundation

/// 家具的**美术原型族**。
///
/// MDS 的家具目录有 2018 件，不可能一件一个建模函数。按"这东西长什么样"归成 23 族，
/// 每族一个参数化建模器，尺寸全部从 `RoomItemDefinition` 取 —— 于是
/// 「同一件家具换个型号」只是尺寸和配色变了，几何骨架不变。
///
/// 这层和 `RoomSurfaceKind` 正交：落地族可以挂墙（挂墙置物架），
/// 挂墙族也能落地（落地镜）。能不能放由 surface 决定，长什么样由 family 决定。
enum RoomItemFamily: String, Codable, Sendable, CaseIterable, Identifiable {
    case bed
    case seating
    case table
    case casework
    case shelving
    case screen
    case computer
    case light
    case flora
    case textile
    case wallDecor
    case sanitary
    case kitchen
    case appliance
    case machine
    case instrument
    case prop
    case storage
    case gym
    case cage
    case vehicle
    case tool
    case structure

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bed: "床"
        case .seating: "椅·沙发"
        case .table: "桌"
        case .casework: "柜·衣柜"
        case .shelving: "架·置物"
        case .screen: "屏幕·电视"
        case .computer: "电脑·外设"
        case .light: "灯具"
        case .flora: "植物"
        case .textile: "地毯·织物"
        case .wallDecor: "墙面装饰"
        case .sanitary: "卫浴"
        case .kitchen: "厨房"
        case .appliance: "家电"
        case .machine: "机器·商用"
        case .instrument: "乐器"
        case .prop: "摆件"
        case .storage: "收纳·箱桶"
        case .gym: "健身"
        case .cage: "宠物·水族"
        case .vehicle: "车·出行"
        case .tool: "工具"
        case .structure: "门窗·结构"
        }
    }

    /// 家具库左栏的图标。都验证过在当前 macOS 上存在。
    var symbol: String {
        switch self {
        case .bed: "bed.double.fill"
        case .seating: "chair.lounge.fill"
        case .table: "table.furniture.fill"
        case .casework: "cabinet.fill"
        case .shelving: "books.vertical.fill"
        case .screen: "tv.fill"
        case .computer: "desktopcomputer"
        case .light: "lamp.floor.fill"
        case .flora: "leaf.fill"
        case .textile: "square.grid.3x3.fill"
        case .wallDecor: "photo.on.rectangle.angled"
        case .sanitary: "bathtub.fill"
        case .kitchen: "fork.knife"
        case .appliance: "fan.fill"
        case .machine: "gearshape.2.fill"
        case .instrument: "pianokeys"
        case .prop: "cube.fill"
        case .storage: "shippingbox.fill"
        case .gym: "figure.strengthtraining.traditional"
        case .cage: "fish.fill"
        case .vehicle: "bicycle"
        case .tool: "hammer.fill"
        case .structure: "door.left.hand.open"
        }
    }

    /// 家具库里这一族的排序：常用的大件排前面，摆件垫底。
    var shelfOrder: Int {
        switch self {
        case .bed: 0
        case .seating: 1
        case .table: 2
        case .casework: 3
        case .shelving: 4
        case .light: 5
        case .textile: 6
        case .flora: 7
        case .wallDecor: 8
        case .screen: 9
        case .computer: 10
        case .kitchen: 11
        case .sanitary: 12
        case .appliance: 13
        case .instrument: 14
        case .machine: 15
        case .gym: 16
        case .cage: 17
        case .vehicle: 18
        case .storage: 19
        case .tool: 20
        case .structure: 21
        case .prop: 22
        }
    }
}
