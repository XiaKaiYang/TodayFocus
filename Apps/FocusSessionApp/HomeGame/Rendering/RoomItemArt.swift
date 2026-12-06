import AppKit
import SceneKit

/// 房间初始精致家具（`RoomFixture`）的原型缓存。
///
/// 由 `HomeSceneKitNSView` 在构建手调家具时注册原型节点，
/// 当玩家从「家具库」重新摆出或预览缩略图时，直接克隆原版手调节点。
enum RoomFixtureArt {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var prototypes: [String: SCNNode] = [:]

    static func registerPrototype(_ node: SCNNode, for itemID: String) {
        let clone = node.clone()
        lock.lock()
        prototypes[itemID] = clone
        lock.unlock()
    }

    static func node(for itemID: String) -> SCNNode? {
        lock.lock()
        let proto = prototypes[itemID]
        lock.unlock()
        return proto?.clone()
    }
}

/// 家具的程序化建模。
///
/// 为什么不用模型文件：小屋只有 11 类家具，程序化几何能跟着 `RoomItemDefinition`
/// 的尺寸走 —— 玩家缩放家具时，碰撞盒和视觉一起变，不会出现"模型缩了但占地没缩"。
/// 真到了几十种家具的规模，再换成 glTF 资产（MDS 走的就是 Addressables + prefab）。
enum RoomItemArt {
    // MARK: - 调色板

    private enum Palette {
        static let walnut = NSColor(srgbRed: 0.52, green: 0.36, blue: 0.22, alpha: 1)
        static let oak = NSColor(srgbRed: 0.62, green: 0.46, blue: 0.29, alpha: 1)
        static let cream = NSColor(srgbRed: 0.95, green: 0.90, blue: 0.82, alpha: 1)
        static let linen = NSColor(srgbRed: 0.90, green: 0.88, blue: 0.83, alpha: 1)
        static let coral = NSColor(srgbRed: 0.86, green: 0.42, blue: 0.34, alpha: 1)
        static let sage = NSColor(srgbRed: 0.46, green: 0.60, blue: 0.44, alpha: 1)
        static let brass = NSColor(srgbRed: 0.78, green: 0.63, blue: 0.31, alpha: 1)
        static let ink = NSColor(srgbRed: 0.18, green: 0.17, blue: 0.20, alpha: 1)
        static let paper = NSColor(srgbRed: 0.96, green: 0.94, blue: 0.88, alpha: 1)
        static let terracotta = NSColor(srgbRed: 0.72, green: 0.44, blue: 0.32, alpha: 1)
    }

    /// 可染色家具的候选色。UI 里直接铺成色板。
    static let swatches: [String] = [
        "#E8D9C0", "#C9A227", "#D96C4F", "#7C9A6B",
        "#5B7DB1", "#8E6C88", "#3F4A56", "#B8B2A6"
    ]

    // MARK: - 入口

    /// 一件家具的完整节点。
    ///
    /// 三条路：
    /// 1. 手调美术（`kind` 有值，小屋原生那 20 件）；
    /// 2. 逐件还原的原版造型（`MDSFurnitureArt`，从本机 MDS 模型的网格拟合而来）；
    /// 3. 参数化族建模器兜底（原版数据缺失时）。
    ///
    /// 对调用方是同一个函数。
    static func node(for placement: RoomPlacement, definition: RoomItemDefinition) -> SCNNode {
        let root = SCNNode()
        root.name = placement.id.uuidString
        let tint = placement.colorHex.flatMap(color(fromHex:))

        let body: SCNNode
        if let highDetail = nativeHighDetailNode(definition, tint: tint) {
            body = highDetail
        } else if let kind = definition.kind {
            switch kind {
            case .bed: body = makeBed(definition, tint: tint)
            case .bookshelf: body = makeBookshelf(definition, tint: tint)
            case .rug: body = makeRug(definition, tint: tint)
            case .plant: body = makePlant(definition, tint: tint)
            case .lamp: body = makeLamp(definition, tint: tint)
            case .wallArt: body = makeWallArt(definition, tint: tint)
            case .wallShelf: body = makeWallShelf(definition, tint: tint)
            case .windowSeat: body = makeWindowSeat(definition, tint: tint)
            case .hearthPot: body = makeHearthPot(definition, tint: tint)
            case .wallClock: body = makeWallClock(definition, tint: tint)
            case .desk: body = makeDesk(definition, tint: tint)
            }
        } else if let fixtureReplica = RoomFixtureArt.node(for: definition.id) {
            body = fixtureReplica
        } else if let replica = MDSFurnitureArt.node(for: definition.id, tint: tint) {
            // 有原版逐件造型就用原版。这是「不同床长得不一样」的唯一可靠来源。
            body = replica
        } else {
            body = RoomFurnitureArt.node(for: definition, tint: tint)
        }

        if placement.mirrored {
            body.scale = SCNVector3(-1, 1, 1)
        }
        root.addChildNode(body)

        // 隐式碰撞拾取体（解决细线、空心家具及床上小物件难以点击的问题）
        let hitBox = SCNBox(
            width: max(CGFloat(definition.width), 0.35),
            height: max(CGFloat(definition.height), 0.35),
            length: max(CGFloat(definition.depth), definition.surface == .wall ? 0.32 : 0.35),
            chamferRadius: 0.01
        )
        let hitMat = SCNMaterial()
        hitMat.colorBufferWriteMask = []
        hitMat.writesToDepthBuffer = false
        hitBox.firstMaterial = hitMat
        let hitProxy = SCNNode(geometry: hitBox)
        hitProxy.name = "hitProxy.\(placement.id.uuidString)"
        hitProxy.castsShadow = false
        switch definition.surface {
        case .floor:
            hitProxy.position = SCNVector3(0, CGFloat(definition.height) / 2, 0)
        case .wall:
            hitProxy.position = SCNVector3(0, 0, CGFloat(hitBox.length) / 2)
        case .ceiling:
            hitProxy.position = SCNVector3(0, -CGFloat(definition.height) / 2, 0)
        }
        root.addChildNode(hitProxy)

        return root
    }

    /// 将小屋原生 20 件家具直接映射为高精度真实 3D 模型（保持原有物理包围盒、染色与旋转规则完全不变）。
    private static func nativeHighDetailNode(
        _ definition: RoomItemDefinition,
        tint: NSColor?
    ) -> SCNNode? {
        let w = definition.width
        let h = definition.height
        let d = definition.depth

        switch definition.id {
        case "bed.quilt":
            return MDSFurnitureArt.fittedNode(
                for: "mds.messy.bed.1",
                width: w, height: 0.92, depth: d,
                surface: .floor, tint: tint, rotateY: .pi
            )
        case "bed.linen":
            return MDSFurnitureArt.fittedNode(
                for: "mds.bed.for.2.people.1",
                width: w, height: 0.78, depth: d,
                surface: .floor, tint: tint, rotateY: -.pi / 2
            )
        case "shelf.oak", "shelf.painted":
            let woodColor = tint ?? (definition.id == "shelf.oak"
                ? NSColor(srgbRed: 0.60, green: 0.44, blue: 0.28, alpha: 1.0)
                : NSColor(srgbRed: 0.92, green: 0.90, blue: 0.86, alpha: 1.0))
            return makeHighDetailBookshelf(width: w, height: h, depth: d, color: woodColor)
        case "rug.woven":
            return MDSFurnitureArt.fittedNode(
                for: "mds.carpet.3",
                width: w, height: 0.025, depth: d,
                surface: .floor, tint: tint
            )
        case "rug.round":
            return MDSFurnitureArt.fittedNode(
                for: "mds.fluffy.carpet.round",
                width: w, height: 0.035, depth: d,
                surface: .floor, tint: tint ?? NSColor(srgbRed: 0.88, green: 0.62, blue: 0.46, alpha: 1)
            )
        case "plant.fern":
            return MDSFurnitureArt.fittedNode(
                for: "mds.flower24",
                width: w, height: h, depth: d,
                surface: .floor, tint: tint
            )
        case "plant.bloom":
            return MDSFurnitureArt.fittedNode(
                for: "mds.ikebana.flower.vase.2.copy",
                width: w, height: h, depth: d,
                surface: .floor, tint: tint
            )
        case "lamp.floor", "lamp.paper":
            let lampID = definition.id == "lamp.floor" ? "mds.standing.lamp1" : "mds.bedside.lamps.standing.2"
            guard let lamp = MDSFurnitureArt.fittedNode(
                for: lampID,
                width: w, height: h, depth: d,
                surface: .floor, tint: tint
            ) else { return nil }
            let light = SCNLight()
            light.type = .omni
            light.color = tint ?? Palette.cream
            light.intensity = 180
            light.attenuationStartDistance = 0.2
            light.attenuationEndDistance = 3.6
            let lightNode = SCNNode()
            lightNode.light = light
            lightNode.position = SCNVector3(0, CGFloat(h) - 0.24, 0)
            lamp.addChildNode(lightNode)
            return lamp
        case "seat.cushion":
            return MDSFurnitureArt.fittedNode(
                for: "mds.floor.sofa.with.coushions",
                width: w, height: h, depth: d,
                surface: .floor, tint: tint, rotateY: -.pi / 2
            )
        case "seat.crate":
            return MDSFurnitureArt.fittedNode(
                for: "mds.mini.sofa",
                width: w, height: h, depth: d,
                surface: .floor, tint: tint, rotateY: .pi
            )
        case "pot.herb":
            return MDSFurnitureArt.fittedNode(
                for: "mds.plant.8",
                width: w, height: h, depth: d,
                surface: .floor, tint: tint
            )
        case "pot.fern":
            return MDSFurnitureArt.fittedNode(
                for: "mds.plant3.2",
                width: w, height: h, depth: d,
                surface: .floor, tint: tint
            )
        case "art.sun":
            return MDSFurnitureArt.fittedNode(
                for: "mds.picture.057",
                width: w, height: h, depth: d,
                surface: .wall, tint: tint
            )
        case "art.botanical":
            return MDSFurnitureArt.fittedNode(
                for: "mds.picture.034",
                width: w, height: h, depth: d,
                surface: .wall, tint: tint
            )
        case "wallshelf.oak", "wallshelf.spice":
            return MDSFurnitureArt.fittedNode(
                for: "mds.thread.shelf",
                width: w, height: max(h, 0.55), depth: d,
                surface: .wall, tint: tint
            )
        case "clock.round":
            return MDSFurnitureArt.fittedNode(
                for: "mds.small.wall.clock",
                width: w, height: h, depth: d,
                surface: .wall, tint: tint
            )
        case "clock.square":
            return MDSFurnitureArt.fittedNode(
                for: "mds.big.wall.clock.2",
                width: w, height: h, depth: d,
                surface: .wall, tint: tint
            )
        case "desk.oak", "desk.walnut":
            return MDSFurnitureArt.fittedNode(
                for: "mds.pc.desk.1",
                width: w, height: h, depth: d,
                surface: .floor, tint: tint
            )
        default:
            return nil
        }
    }

    // MARK: - 床

    private static func makeBed(_ definition: RoomItemDefinition, tint: NSColor?) -> SCNNode {
        let node = SCNNode()
        let w = CGFloat(definition.width)
        let d = CGFloat(definition.depth)

        let frame = box(w, 0.26, d, material(Palette.walnut, roughness: 0.65))
        frame.position = SCNVector3(0, 0.15, 0)
        node.addChildNode(frame)

        let headboard = box(w, 0.78, 0.10, material(Palette.walnut, roughness: 0.6))
        headboard.position = SCNVector3(0, 0.47, -d / 2 + 0.05)
        node.addChildNode(headboard)

        let mattress = box(w - 0.12, 0.20, d - 0.14, material(Palette.linen, roughness: 0.9), chamfer: 0.04)
        mattress.position = SCNVector3(0, 0.38, 0)
        node.addChildNode(mattress)

        let quiltColor = tint ?? Palette.coral
        let quilt = box(w - 0.04, 0.11, d * 0.60, material(quiltColor, roughness: 0.92), chamfer: 0.03)
        quilt.position = SCNVector3(0, 0.50, d * 0.16)
        node.addChildNode(quilt)

        let pillow = box(w * 0.36, 0.13, 0.34, material(Palette.paper, roughness: 0.95), chamfer: 0.05)
        pillow.position = SCNVector3(-w * 0.19, 0.55, -d / 2 + 0.36)
        node.addChildNode(pillow)

        let pillow2 = pillow.clone()
        pillow2.position = SCNVector3(w * 0.19, 0.55, -d / 2 + 0.36)
        node.addChildNode(pillow2)

        return node
    }

    // MARK: - 书架（高精隔板实木书柜）

    private static func makeHighDetailBookshelf(width: Double, height: Double, depth: Double, color: NSColor) -> SCNNode {
        let node = SCNNode()
        let w = CGFloat(width)
        let h = CGFloat(height)
        let d = CGFloat(depth)

        let woodMat = SCNMaterial()
        woodMat.lightingModel = .physicallyBased
        woodMat.diffuse.contents = color
        woodMat.roughness.contents = 0.58
        woodMat.metalness.contents = 0.05

        let darkMat = SCNMaterial()
        darkMat.lightingModel = .physicallyBased
        let darkColor = color.blended(withFraction: 0.25, of: .black) ?? color
        darkMat.diffuse.contents = darkColor
        darkMat.roughness.contents = 0.65

        // 1. 实木背板
        let backGeom = SCNBox(width: w - 0.06, height: h - 0.08, length: 0.024, chamferRadius: 0.005)
        backGeom.firstMaterial = darkMat
        let backNode = SCNNode(geometry: backGeom)
        backNode.position = SCNVector3(0, h / 2, -d / 2 + 0.015)
        backNode.castsShadow = true
        node.addChildNode(backNode)

        // 2. 左右两侧厚实立板（侧柱）
        for side: CGFloat in [-1.0, 1.0] {
            let sideGeom = SCNBox(width: 0.045, height: h, length: d, chamferRadius: 0.008)
            sideGeom.firstMaterial = woodMat
            let sideNode = SCNNode(geometry: sideGeom)
            sideNode.position = SCNVector3(side * (w / 2 - 0.0225), h / 2, 0)
            sideNode.castsShadow = true
            node.addChildNode(sideNode)
        }

        // 3. 顶部装饰檐线顶冠
        let crownGeom = SCNBox(width: w + 0.04, height: 0.065, length: d + 0.03, chamferRadius: 0.012)
        crownGeom.firstMaterial = woodMat
        let crownNode = SCNNode(geometry: crownGeom)
        crownNode.position = SCNVector3(0, h - 0.032, 0)
        crownNode.castsShadow = true
        node.addChildNode(crownNode)

        // 4. 底部稳固地台踢脚板
        let baseGeom = SCNBox(width: w, height: 0.08, length: d, chamferRadius: 0.01)
        baseGeom.firstMaterial = woodMat
        let bNode = SCNNode(geometry: baseGeom)
        bNode.position = SCNVector3(0, 0.04, 0)
        bNode.castsShadow = true
        node.addChildNode(bNode)

        // 5. 5 层贯穿式厚实水平隔板（清晰可见实木隔板，解决无隔板与悬空问题）
        let shelfCount = 5
        let shelfThickness: CGFloat = 0.038
        let shelfYs: [CGFloat] = (0..<shelfCount).map { i in
            0.08 + (h - 0.16) * CGFloat(i) / CGFloat(shelfCount - 1)
        }

        for (idx, y) in shelfYs.enumerated() {
            let shelfGeom = SCNBox(width: w - 0.08, height: shelfThickness, length: d - 0.025, chamferRadius: 0.006)
            shelfGeom.firstMaterial = woodMat
            let sNode = SCNNode(geometry: shelfGeom)
            sNode.position = SCNVector3(0, y, 0.005)
            sNode.castsShadow = true
            node.addChildNode(sNode)

            // 在第 1、2、3 层实木隔板上稳稳立放精装书本组与绿植摆件
            if idx == 1 {
                if let books = MDSFurnitureArt.fittedNode(
                    for: "mds.book.pack.chaotic",
                    width: 0.38, height: 0.32, depth: 0.24,
                    surface: .floor
                ) {
                    books.position = SCNVector3(-w * 0.22, y + shelfThickness / 2, 0)
                    node.addChildNode(books)
                }
            } else if idx == 2 {
                if let plant = MDSFurnitureArt.fittedNode(
                    for: "mds.miniature.plant",
                    width: 0.18, height: 0.22, depth: 0.18,
                    surface: .floor
                ) {
                    plant.position = SCNVector3(w * 0.25, y + shelfThickness / 2, 0)
                    node.addChildNode(plant)
                }
                if let books2 = MDSFurnitureArt.fittedNode(
                    for: "mds.book.pack.chaotic",
                    width: 0.35, height: 0.28, depth: 0.22,
                    surface: .floor
                ) {
                    books2.position = SCNVector3(-w * 0.15, y + shelfThickness / 2, 0)
                    node.addChildNode(books2)
                }
            } else if idx == 3 {
                if let books3 = MDSFurnitureArt.fittedNode(
                    for: "mds.book.pack.chaotic",
                    width: 0.40, height: 0.34, depth: 0.24,
                    surface: .floor
                ) {
                    books3.position = SCNVector3(w * 0.18, y + shelfThickness / 2, 0)
                    node.addChildNode(books3)
                }
            }
        }

        return node
    }

    // MARK: - 书架

    private static func makeBookshelf(_ definition: RoomItemDefinition, tint: NSColor?) -> SCNNode {
        let node = SCNNode()
        let w = CGFloat(definition.width)
        let h = CGFloat(definition.height)
        let d = CGFloat(definition.depth)
        let wood = material(tint ?? Palette.walnut, roughness: 0.68)

        let back = box(w, h, 0.04, wood)
        back.position = SCNVector3(0, h / 2, -d / 2 + 0.02)
        node.addChildNode(back)

        for side in [-1.0, 1.0] {
            let panel = box(0.04, h, d, wood)
            panel.position = SCNVector3(CGFloat(side) * (w / 2 - 0.02), h / 2, 0)
            node.addChildNode(panel)
        }

        let shelfCount = 4
        for index in 0...shelfCount {
            let y = h * CGFloat(index) / CGFloat(shelfCount)
            let shelf = box(w - 0.06, 0.04, d - 0.02, wood)
            shelf.position = SCNVector3(0, max(0.03, y), 0)
            node.addChildNode(shelf)
        }

        // 几本颜色不同的书，让空架子看起来像"有人住"。
        let bookColors: [NSColor] = [Palette.coral, Palette.sage, Palette.brass, Palette.ink, Palette.terracotta]
        for index in 0..<shelfCount {
            let y = h * CGFloat(index) / CGFloat(shelfCount) + 0.02
            var cursor = -w / 2 + 0.12
            let count = 3 + (index % 3)
            for bookIndex in 0..<count {
                let bookWidth = CGFloat(0.035 + Double(bookIndex % 2) * 0.012)
                let bookHeight = CGFloat(0.18 + Double((index + bookIndex) % 3) * 0.035)
                let book = box(bookWidth, bookHeight, d * 0.55, material(bookColors[(index + bookIndex) % bookColors.count], roughness: 0.9))
                book.position = SCNVector3(cursor, y + bookHeight / 2, 0.02)
                node.addChildNode(book)
                cursor += bookWidth + 0.012
            }
        }
        return node
    }

    // MARK: - 地毯

    private static func makeRug(_ definition: RoomItemDefinition, tint: NSColor?) -> SCNNode {
        let node = SCNNode()
        let w = CGFloat(definition.width)
        let d = CGFloat(definition.depth)
        let base = tint ?? Palette.coral

        let rug = box(w, 0.025, d, material(base.withAlphaComponent(0.95), roughness: 1.0), chamfer: 0.02)
        rug.position = SCNVector3(0, 0.013, 0)
        node.addChildNode(rug)

        let border = box(w - 0.18, 0.028, d - 0.18, material(base.blended(withFraction: 0.35, of: .black) ?? base, roughness: 1.0), chamfer: 0.02)
        border.position = SCNVector3(0, 0.014, 0)
        node.addChildNode(border)

        return node
    }

    // MARK: - 盆栽

    private static func makePlant(_ definition: RoomItemDefinition, tint: NSColor?) -> SCNNode {
        let node = SCNNode()
        let potColor = tint ?? Palette.terracotta

        let pot = SCNCylinder(radius: CGFloat(definition.width) * 0.30, height: 0.30)
        pot.firstMaterial = material(potColor, roughness: 0.8)
        let potNode = SCNNode(geometry: pot)
        potNode.position = SCNVector3(0, 0.15, 0)
        node.addChildNode(potNode)

        let soil = SCNCylinder(radius: CGFloat(definition.width) * 0.27, height: 0.02)
        soil.firstMaterial = material(NSColor(srgbRed: 0.26, green: 0.19, blue: 0.14, alpha: 1), roughness: 1)
        let soilNode = SCNNode(geometry: soil)
        soilNode.position = SCNVector3(0, 0.30, 0)
        node.addChildNode(soilNode)

        let leafMat = material(Palette.sage, roughness: 0.85)
        for index in 0..<6 {
            let leaf = SCNSphere(radius: 0.16)
            leaf.firstMaterial = leafMat
            let leafNode = SCNNode(geometry: leaf)
            let angle = Double(index) * .pi / 3
            leafNode.scale = SCNVector3(0.45, 1.0, 0.22)
            leafNode.position = SCNVector3(
                CGFloat(cos(angle) * 0.12),
                CGFloat(0.42 + Double(index % 3) * 0.12),
                CGFloat(sin(angle) * 0.12)
            )
            leafNode.eulerAngles = SCNVector3(0, CGFloat(angle), CGFloat(0.35))
            node.addChildNode(leafNode)
        }
        return node
    }

    // MARK: - 落地灯

    private static func makeLamp(_ definition: RoomItemDefinition, tint: NSColor?) -> SCNNode {
        let node = SCNNode()
        let metal = material(Palette.brass, roughness: 0.35, metalness: 0.7)

        let base = SCNCylinder(radius: CGFloat(definition.width) * 0.35, height: 0.05)
        base.firstMaterial = metal
        let baseNode = SCNNode(geometry: base)
        baseNode.position = SCNVector3(0, 0.025, 0)
        node.addChildNode(baseNode)

        let pole = SCNCylinder(radius: 0.022, height: CGFloat(definition.height) - 0.42)
        pole.firstMaterial = metal
        let poleNode = SCNNode(geometry: pole)
        poleNode.position = SCNVector3(0, (CGFloat(definition.height) - 0.42) / 2 + 0.05, 0)
        node.addChildNode(poleNode)

        let shadeColor = tint ?? Palette.cream
        let shade = SCNCone(topRadius: 0.09, bottomRadius: 0.24, height: 0.30)
        let shadeMat = material(shadeColor, roughness: 0.9)
        shadeMat.emission.contents = shadeColor.withAlphaComponent(0.55)
        shade.firstMaterial = shadeMat
        let shadeNode = SCNNode(geometry: shade)
        shadeNode.position = SCNVector3(0, CGFloat(definition.height) - 0.24, 0)
        node.addChildNode(shadeNode)

        let light = SCNLight()
        light.type = .omni
        light.color = shadeColor
        light.intensity = 220
        light.attenuationStartDistance = 0.2
        light.attenuationEndDistance = 4.0
        let lightNode = SCNNode()
        lightNode.light = light
        lightNode.position = SCNVector3(0, CGFloat(definition.height) - 0.30, 0)
        node.addChildNode(lightNode)

        return node
    }

    // MARK: - 挂画

    private static func makeWallArt(_ definition: RoomItemDefinition, tint: NSColor?) -> SCNNode {
        let node = SCNNode()
        let w = CGFloat(definition.width)
        let h = CGFloat(definition.height)

        let frame = box(w, h, 0.05, material(Palette.walnut, roughness: 0.55))
        frame.position = SCNVector3(0, 0, 0.025)
        node.addChildNode(frame)

        let canvas = box(w - 0.10, h - 0.10, 0.02, material(tint ?? Palette.coral, roughness: 0.95))
        canvas.position = SCNVector3(0, 0, 0.055)
        node.addChildNode(canvas)

        // 一条浅色横带，让画面不是一块纯色。
        let stripe = box(w - 0.16, (h - 0.10) * 0.28, 0.005, material(Palette.paper.withAlphaComponent(0.65), roughness: 1))
        stripe.position = SCNVector3(0, -(h - 0.10) * 0.16, 0.068)
        node.addChildNode(stripe)

        return node
    }

    // MARK: - 墙上置物架

    private static func makeWallShelf(_ definition: RoomItemDefinition, tint: NSColor?) -> SCNNode {
        let node = SCNNode()
        let w = CGFloat(definition.width)
        let d = CGFloat(definition.depth)
        let wood = material(tint ?? Palette.oak, roughness: 0.7)

        let plank = box(w, 0.05, d, wood)
        plank.position = SCNVector3(0, 0, d / 2)
        node.addChildNode(plank)

        for side in [-1.0, 1.0] {
            let bracket = box(0.04, 0.16, d * 0.8, material(Palette.ink, roughness: 0.4, metalness: 0.6))
            bracket.position = SCNVector3(CGFloat(side) * (w / 2 - 0.10), -0.08, d * 0.4)
            node.addChildNode(bracket)
        }

        let jar = SCNCylinder(radius: 0.05, height: 0.14)
        jar.firstMaterial = material(Palette.paper, roughness: 0.5)
        let jarNode = SCNNode(geometry: jar)
        jarNode.position = SCNVector3(-w * 0.28, 0.10, d / 2)
        node.addChildNode(jarNode)

        let candle = SCNCylinder(radius: 0.04, height: 0.10)
        candle.firstMaterial = material(Palette.cream, roughness: 0.9)
        let candleNode = SCNNode(geometry: candle)
        candleNode.position = SCNVector3(w * 0.26, 0.08, d / 2)
        node.addChildNode(candleNode)

        return node
    }

    // MARK: - 窗边坐榻

    private static func makeWindowSeat(_ definition: RoomItemDefinition, tint: NSColor?) -> SCNNode {
        let node = SCNNode()
        let w = CGFloat(definition.width)
        let d = CGFloat(definition.depth)
        let body = box(w, 0.40, d, material(Palette.oak, roughness: 0.75))
        body.position = SCNVector3(0, 0.20, 0)
        node.addChildNode(body)

        let cushion = box(w - 0.06, 0.14, d - 0.06, material(tint ?? Palette.coral, roughness: 0.95), chamfer: 0.05)
        cushion.position = SCNVector3(0, 0.47, 0)
        node.addChildNode(cushion)

        return node
    }

    // MARK: - 壁炉陶罐

    private static func makeHearthPot(_ definition: RoomItemDefinition, tint: NSColor?) -> SCNNode {
        let node = SCNNode()
        let pot = SCNCylinder(radius: CGFloat(definition.width) * 0.34, height: 0.42)
        pot.firstMaterial = material(tint ?? Palette.terracotta, roughness: 0.85)
        let potNode = SCNNode(geometry: pot)
        potNode.position = SCNVector3(0, 0.21, 0)
        node.addChildNode(potNode)

        let leafMat = material(Palette.sage, roughness: 0.9)
        for index in 0..<5 {
            let leaf = SCNSphere(radius: 0.13)
            leaf.firstMaterial = leafMat
            let leafNode = SCNNode(geometry: leaf)
            let angle = Double(index) * .pi * 0.4
            leafNode.scale = SCNVector3(0.35, 1.0, 0.2)
            leafNode.position = SCNVector3(CGFloat(cos(angle) * 0.08), CGFloat(0.52 + Double(index % 2) * 0.10), CGFloat(sin(angle) * 0.08))
            leafNode.eulerAngles = SCNVector3(0, CGFloat(angle), CGFloat(0.3))
            node.addChildNode(leafNode)
        }
        return node
    }

    // MARK: - 挂钟

    private static func makeWallClock(_ definition: RoomItemDefinition, tint: NSColor?) -> SCNNode {
        let node = SCNNode()
        let radius = CGFloat(definition.width) * 0.45

        let rim = SCNCylinder(radius: radius, height: 0.05)
        rim.firstMaterial = material(tint ?? Palette.walnut, roughness: 0.55)
        let rimNode = SCNNode(geometry: rim)
        rimNode.eulerAngles = SCNVector3(CGFloat.pi / 2, 0, 0)
        rimNode.position = SCNVector3(0, 0, 0.03)
        node.addChildNode(rimNode)

        let face = SCNCylinder(radius: radius * 0.86, height: 0.02)
        face.firstMaterial = material(Palette.paper, roughness: 0.9)
        let faceNode = SCNNode(geometry: face)
        faceNode.eulerAngles = SCNVector3(CGFloat.pi / 2, 0, 0)
        faceNode.position = SCNVector3(0, 0, 0.055)
        node.addChildNode(faceNode)

        let handMat = material(Palette.ink, roughness: 0.5)
        let hourHand = box(0.02, radius * 0.44, 0.012, handMat)
        hourHand.position = SCNVector3(0, radius * 0.22, 0.07)
        node.addChildNode(hourHand)

        let minuteHand = box(0.018, radius * 0.66, 0.012, handMat)
        minuteHand.position = SCNVector3(radius * 0.18, radius * 0.30, 0.07)
        minuteHand.eulerAngles = SCNVector3(0, 0, -0.7)
        node.addChildNode(minuteHand)

        return node
    }

    // MARK: - 书桌（固定件的备用实现）

    private static func makeDesk(_ definition: RoomItemDefinition, tint: NSColor?) -> SCNNode {
        let node = SCNNode()
        let w = CGFloat(definition.width)
        let d = CGFloat(definition.depth)
        let top = box(w, 0.07, d, material(tint ?? Palette.walnut, roughness: 0.5))
        top.position = SCNVector3(0, CGFloat(definition.height), 0)
        node.addChildNode(top)
        for side in [-1.0, 1.0] {
            let leg = box(0.08, CGFloat(definition.height), 0.08, material(Palette.ink, roughness: 0.4, metalness: 0.6))
            leg.position = SCNVector3(CGFloat(side) * (w / 2 - 0.12), CGFloat(definition.height) / 2, 0)
            node.addChildNode(leg)
        }
        return node
    }

    // MARK: - 小工具

    private static func material(
        _ color: NSColor,
        roughness: CGFloat = 0.7,
        metalness: CGFloat = 0
    ) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.roughness.contents = roughness
        material.metalness.contents = metalness
        return material
    }

    private static func box(
        _ width: CGFloat,
        _ height: CGFloat,
        _ depth: CGFloat,
        _ material: SCNMaterial,
        chamfer: CGFloat = 0.008
    ) -> SCNNode {
        let geometry = SCNBox(width: width, height: height, length: depth, chamferRadius: chamfer)
        geometry.firstMaterial = material
        let node = SCNNode(geometry: geometry)
        node.castsShadow = true
        return node
    }

    static func color(fromHex hex: String) -> NSColor? {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let raw = UInt32(value, radix: 16) else { return nil }
        return NSColor(
            srgbRed: CGFloat((raw >> 16) & 0xFF) / 255,
            green: CGFloat((raw >> 8) & 0xFF) / 255,
            blue: CGFloat(raw & 0xFF) / 255,
            alpha: 1
        )
    }
}
