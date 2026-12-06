import Foundation

enum FurnitureSlot: String, Codable, CaseIterable, Identifiable, Sendable {
    case desk
    case bed
    case bookshelf
    case rug
    case plant
    case lamp
    case wallArt
    case wallShelf
    case windowSeat
    case hearthPot
    case wallClock

    var id: String { rawValue }

    var title: String {
        switch self {
        case .desk: "书桌"
        case .bed: "床"
        case .bookshelf: "书架"
        case .rug: "地毯"
        case .plant: "盆栽"
        case .lamp: "灯"
        case .wallArt: "挂画"
        case .wallShelf: "墙上置物架"
        case .windowSeat: "窗边坐榻"
        case .hearthPot: "壁炉陶罐"
        case .wallClock: "挂钟"
        }
    }

    var detail: String {
        switch self {
        case .desk: "坐下专注的地方，永远保留一张书桌"
        case .bed: "睡觉休息的角落"
        case .bookshelf: "放书和小摆件"
        case .rug: "铺在地板中央"
        case .plant: "让房间有点呼吸"
        case .lamp: "傍晚的暖光"
        case .wallArt: "挂在左墙"
        case .wallShelf: "挂在右墙"
        case .windowSeat: "窗下的软垫"
        case .hearthPot: "壁炉旁的陶罐"
        case .wallClock: "提醒你慢慢来"
        }
    }

    var isWallMounted: Bool {
        switch self {
        case .wallArt, .wallShelf, .wallClock:
            true
        default:
            false
        }
    }

    static var shopOrder: [FurnitureSlot] {
        [.desk, .bed, .bookshelf, .rug, .plant, .lamp, .windowSeat, .hearthPot, .wallArt, .wallShelf, .wallClock]
    }
}

struct HomeFootprint: Equatable, Sendable {
    var width: Double
    var depth: Double
}

enum FurnitureSprite: String, Sendable {
    case deskOak
    case deskWalnut
    case bedQuilt
    case bedLinen
    case shelfOak
    case shelfPainted
    case rugWoven
    case rugRound
    case plantFern
    case plantBloom
    case lampFloor
    case lampPaper
    case artSun
    case artBotanical
    case shelfWallOak
    case shelfWallSpice
    case seatCushion
    case seatCrate
    case potHerb
    case potFern
    case clockRound
    case clockSquare
}

struct FurnitureItem: Identifiable, Equatable, Sendable {
    let id: String
    let slot: FurnitureSlot
    let name: String
    let blurb: String
    let price: Int
    let sprite: FurnitureSprite
    let footprint: HomeFootprint
    let collidable: Bool
    let depthBias: Double
    /// 累计专注多少**分钟**之后，这件东西才出现在商店里。
    ///
    /// 为什么需要这个：22 件家具原来从第一天就全部可见可买，总价 1085 金币
    /// = 1085 分钟 = 18 小时专注，而专注工具要用 365 小时以上。
    /// 更糟的是玩家不需要买全 —— 只要 8 件便宜的就能把 10 个槽位填满，
    /// 那是 318 金币 = **5.3 小时**。也就是说第 3 天装修这条线就通关了。
    ///
    /// 现在按「玩家会怎么逛商店」分档：便宜的先出现，让第一次专注结束
    /// 就有东西可买；贵的按专注时长逐步放出，制造「再专注 2 小时它就解锁了」
    /// 这种明确的下一个目标。
    var unlockMinutes: Int = 0
}

enum HomeCatalog {
    static let allItems: [FurnitureItem] = [
        FurnitureItem(
            id: "desk.oak",
            slot: .desk,
            name: "橡木书桌",
            blurb: "桌面有一点旧划痕，正好放下今日任务。",
            price: 0,
            sprite: .deskOak,
            footprint: HomeFootprint(width: 1.55, depth: 1.05),
            collidable: true,
            depthBias: 0.55,
            unlockMinutes: 0
        ),
        FurnitureItem(
            id: "desk.walnut",
            slot: .desk,
            name: "胡桃木书桌",
            blurb: "深色木纹，配黄铜台灯最好看。",
            price: 480,
            sprite: .deskWalnut,
            footprint: HomeFootprint(width: 1.55, depth: 1.05),
            collidable: true,
            depthBias: 0.55,
            unlockMinutes: 6000
        ),
        FurnitureItem(
            id: "bed.quilt",
            slot: .bed,
            name: "拼布小床",
            blurb: "被子晒过太阳，睡前总有暖味。",
            price: 0,
            sprite: .bedQuilt,
            footprint: HomeFootprint(width: 1.5, depth: 2.6),
            collidable: true,
            depthBias: 0.35,
            unlockMinutes: 0
        ),
        FurnitureItem(
            id: "bed.linen",
            slot: .bed,
            name: "亚麻大床",
            blurb: "浅色床品，房间一下就亮起来。",
            price: 700,
            sprite: .bedLinen,
            footprint: HomeFootprint(width: 1.5, depth: 2.6),
            collidable: true,
            depthBias: 0.35,
            unlockMinutes: 12000
        ),
        FurnitureItem(
            id: "shelf.oak",
            slot: .bookshelf,
            name: "旧木书架",
            blurb: "三层，刚好塞下最近在看的书。",
            price: 0,
            sprite: .shelfOak,
            footprint: HomeFootprint(width: 1.25, depth: 0.75),
            collidable: true,
            depthBias: 0.25,
            unlockMinutes: 0
        ),
        FurnitureItem(
            id: "shelf.painted",
            slot: .bookshelf,
            name: "奶油书架",
            blurb: "刷成奶油色，边角故意留了点木色。",
            price: 560,
            sprite: .shelfPainted,
            footprint: HomeFootprint(width: 1.25, depth: 0.75),
            collidable: true,
            depthBias: 0.25,
            unlockMinutes: 7800
        ),
        FurnitureItem(
            id: "rug.woven",
            slot: .rug,
            name: "珊瑚编织毯",
            blurb: "脚踩上去软软的，猫也很喜欢。",
            price: 20,
            sprite: .rugWoven,
            footprint: HomeFootprint(width: 3.8, depth: 2.8),
            collidable: false,
            depthBias: 0,
            unlockMinutes: 0
        ),
        FurnitureItem(
            id: "rug.round",
            slot: .rug,
            name: "苔绿圆毯",
            blurb: "圆圆的，像林子里的一块青苔。",
            price: 170,
            sprite: .rugRound,
            footprint: HomeFootprint(width: 3.2, depth: 3.2),
            collidable: false,
            depthBias: 0,
            unlockMinutes: 360
        ),
        FurnitureItem(
            id: "plant.fern",
            slot: .plant,
            name: "蕨叶盆栽",
            blurb: "叶子会朝窗那边长。",
            price: 25,
            sprite: .plantFern,
            footprint: HomeFootprint(width: 0.75, depth: 0.75),
            collidable: true,
            depthBias: 0.1,
            unlockMinutes: 0
        ),
        FurnitureItem(
            id: "plant.bloom",
            slot: .plant,
            name: "小花盆栽",
            blurb: "开了一朵不合群的珊瑚色小花。",
            price: 120,
            sprite: .plantBloom,
            footprint: HomeFootprint(width: 0.75, depth: 0.75),
            collidable: true,
            depthBias: 0.1,
            unlockMinutes: 900
        ),
        FurnitureItem(
            id: "lamp.floor",
            slot: .lamp,
            name: "黄铜落地灯",
            blurb: "灯罩下有一小圈像蜂蜜的光。",
            price: 260,
            sprite: .lampFloor,
            footprint: HomeFootprint(width: 0.65, depth: 0.65),
            collidable: true,
            depthBias: 0.1,
            unlockMinutes: 540
        ),
        FurnitureItem(
            id: "lamp.paper",
            slot: .lamp,
            name: "和纸灯",
            blurb: "光很柔，晚上看久了眼睛不累。",
            price: 400,
            sprite: .lampPaper,
            footprint: HomeFootprint(width: 0.7, depth: 0.7),
            collidable: true,
            depthBias: 0.1,
            unlockMinutes: 3000
        ),
        FurnitureItem(
            id: "art.sun",
            slot: .wallArt,
            name: "落日小画",
            blurb: "把院子里的黄昏挂进房间。",
            price: 90,
            sprite: .artSun,
            footprint: HomeFootprint(width: 1.4, depth: 0.2),
            collidable: false,
            depthBias: 0,
            unlockMinutes: 60
        ),
        FurnitureItem(
            id: "art.botanical",
            slot: .wallArt,
            name: "植物标本画",
            blurb: "三片叶子，压得很平整。",
            price: 200,
            sprite: .artBotanical,
            footprint: HomeFootprint(width: 1.4, depth: 0.2),
            collidable: false,
            depthBias: 0,
            unlockMinutes: 1500
        ),
        FurnitureItem(
            id: "wallshelf.oak",
            slot: .wallShelf,
            name: "木搁板",
            blurb: "放几本小书和一盏蜡烛。",
            price: 70,
            sprite: .shelfWallOak,
            footprint: HomeFootprint(width: 1.5, depth: 0.3),
            collidable: false,
            depthBias: 0,
            unlockMinutes: 120
        ),
        FurnitureItem(
            id: "wallshelf.spice",
            slot: .wallShelf,
            name: "香料小架",
            blurb: "一排放调味的玻璃小罐。",
            price: 170,
            sprite: .shelfWallSpice,
            footprint: HomeFootprint(width: 1.5, depth: 0.3),
            collidable: false,
            depthBias: 0,
            unlockMinutes: 1200
        ),
        FurnitureItem(
            id: "seat.cushion",
            slot: .windowSeat,
            name: "窗边软垫",
            blurb: "晒太阳、发呆、看雨都可以。",
            price: 340,
            sprite: .seatCushion,
            footprint: HomeFootprint(width: 1.5, depth: 0.9),
            collidable: true,
            depthBias: 0.2,
            unlockMinutes: 3600
        ),
        FurnitureItem(
            id: "seat.crate",
            slot: .windowSeat,
            name: "木箱坐榻",
            blurb: "旧木箱上铺了一块布，意外地舒服。",
            price: 230,
            sprite: .seatCrate,
            footprint: HomeFootprint(width: 1.5, depth: 0.9),
            collidable: true,
            depthBias: 0.2,
            unlockMinutes: 720
        ),
        FurnitureItem(
            id: "pot.herb",
            slot: .hearthPot,
            name: "香草陶罐",
            blurb: "壁炉边暖烘烘的，长得特别好。",
            price: 60,
            sprite: .potHerb,
            footprint: HomeFootprint(width: 0.6, depth: 0.6),
            collidable: true,
            depthBias: 0.1,
            unlockMinutes: 240
        ),
        FurnitureItem(
            id: "pot.fern",
            slot: .hearthPot,
            name: "陶罐蕨",
            blurb: "一口旧陶罐，几片新叶子。",
            price: 140,
            sprite: .potFern,
            footprint: HomeFootprint(width: 0.6, depth: 0.6),
            collidable: true,
            depthBias: 0.1,
            unlockMinutes: 4800
        ),
        FurnitureItem(
            id: "clock.round",
            slot: .wallClock,
            name: "圆面挂钟",
            blurb: "指针走得很慢，不催人。",
            price: 300,
            sprite: .clockRound,
            footprint: HomeFootprint(width: 0.9, depth: 0.2),
            collidable: false,
            depthBias: 0,
            unlockMinutes: 2100
        ),
        FurnitureItem(
            id: "clock.square",
            slot: .wallClock,
            name: "方木挂钟",
            blurb: "木头外壳，整点会轻轻响一声。",
            price: 440,
            sprite: .clockSquare,
            footprint: HomeFootprint(width: 0.9, depth: 0.2),
            collidable: false,
            depthBias: 0,
            unlockMinutes: 9600
        )
    ]

    static let startingItemIDs: Set<String> = ["desk.oak", "bed.quilt", "shelf.oak"]

    static let startingPlacements: [PlacedFurniture] = [
        PlacedFurniture(slot: .desk, itemID: "desk.oak"),
        PlacedFurniture(slot: .bed, itemID: "bed.quilt"),
        PlacedFurniture(slot: .bookshelf, itemID: "shelf.oak")
    ]

    private static let itemsByID: [String: FurnitureItem] = Dictionary(
        uniqueKeysWithValues: allItems.map { ($0.id, $0) }
    )

    private static let itemsBySlot: [FurnitureSlot: [FurnitureItem]] = Dictionary(
        grouping: allItems,
        by: \.slot
    )

    static func item(id: String) -> FurnitureItem? {
        itemsByID[id]
    }

    static func items(for slot: FurnitureSlot) -> [FurnitureItem] {
        itemsBySlot[slot] ?? []
    }

    static func baseItem(for slot: FurnitureSlot) -> FurnitureItem? {
        items(for: slot).first
    }

    static var shopSlots: [FurnitureSlot] {
        FurnitureSlot.shopOrder
    }
}
