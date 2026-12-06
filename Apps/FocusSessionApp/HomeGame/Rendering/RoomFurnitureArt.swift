import AppKit
import SceneKit

/// 家具的参数化建模。
///
/// 分工：
/// - `RoomItemArt` 管小屋原生那 22 件，一件一个手调函数。
/// - 这里管从 MDS 复刻来的 2018 件，一件一次 `family` 调度。
///
/// 为什么能这么干：MDS 的每件家具都带真实包围盒（见 `MDSFurnitureCatalog` 的注释），
/// 所以"床头柜"和"双门衣柜"的区别主要就是 `width/height/depth` 三个数 ——
/// 同一个建模器吃不同尺寸，出来的就是两件不同的家具。
/// `seed` 再决定配色、抽屉层数、书本数量这些细节，让 74 把椅子不会长得一模一样。
///
/// 坐标系约定（和 `RoomItemArt` 一致，也和 `HomeSceneKitView` 的家具层一致）：
/// - 落地件：x/z 居中，y 从 0（地面）往上长，占满 `height`。
/// - 挂墙件：先按落地件建好，再整体上移半个高度、前移半个厚度 ——
///   于是背面正好贴在墙面 `z = 0`，垂直方向以 `elevation` 为中心。
///   `RoomRules` 就是按"elevation 是中心高度"算的，两边必须一致。
enum RoomFurnitureArt {

    // MARK: - 入口

    /// 返回一件家具的几何，已按落地 / 挂墙摆好位。
    static func node(for definition: RoomItemDefinition, tint: NSColor?) -> SCNNode {
        let w = CGFloat(definition.width)
        let h = CGFloat(definition.height)
        let d = CGFloat(definition.depth)
        let seed = definition.seed
        let skin = Skin(seed: seed, tint: tint)

        let body: SCNNode
        switch definition.family {
        case .bed: body = makeBed(w, h, d, seed, skin)
        case .seating: body = makeSeating(w, h, d, seed, skin)
        case .table: body = makeTable(w, h, d, seed, skin)
        case .casework: body = makeCasework(w, h, d, seed, skin)
        case .shelving: body = makeShelving(w, h, d, seed, skin)
        case .screen: body = makeScreen(w, h, d, seed, skin)
        case .computer: body = makeComputer(w, h, d, seed, skin)
        case .light: body = makeLight(w, h, d, seed, skin, hangs: definition.surface != .floor)
        case .flora: body = makeFlora(w, h, d, seed, skin)
        case .textile: body = makeTextile(w, h, d, seed, skin)
        case .wallDecor: body = makeWallDecor(w, h, d, seed, skin)
        case .sanitary: body = makeSanitary(w, h, d, seed, skin)
        case .kitchen: body = makeKitchen(w, h, d, seed, skin)
        case .appliance: body = makeAppliance(w, h, d, seed, skin)
        case .machine: body = makeMachine(w, h, d, seed, skin)
        case .instrument: body = makeInstrument(w, h, d, seed, skin)
        case .prop: body = makeProp(w, h, d, seed, skin)
        case .storage: body = makeStorage(w, h, d, seed, skin)
        case .gym: body = makeGym(w, h, d, seed, skin)
        case .cage: body = makeCage(w, h, d, seed, skin)
        case .vehicle: body = makeVehicle(w, h, d, seed, skin)
        case .tool: body = makeTool(w, h, d, seed, skin)
        case .structure: body = makeStructure(w, h, d, seed, skin)
        }

        guard definition.surface != .floor else { return body }

        // 挂墙 / 吊顶：整体挪到"背面贴墙、中心对齐 elevation"的位置。
        let wrapper = SCNNode()
        body.position = SCNVector3(0, -h / 2, d / 2)
        wrapper.addChildNode(body)
        return wrapper
    }

    // MARK: - 调色板

    /// 一件家具用到的四种颜色。按 `seed` 抽，`tint` 优先覆盖主材。
    struct Skin {
        let body: NSColor
        let panel: NSColor
        let metal: NSColor
        let accent: NSColor
        let glow: NSColor

        init(seed: UInt32, tint: NSColor?) {
            body = tint ?? RoomFurnitureArt.pick(Wood.all, seed, 1)
            panel = RoomFurnitureArt.pick(Fabric.all, seed, 2)
            metal = RoomFurnitureArt.pick(Metal.all, seed, 3)
            accent = RoomFurnitureArt.pick(Fabric.all, seed, 4)
            glow = RoomFurnitureArt.pick(Glow.all, seed, 5)
        }
    }

    enum Wood {
        static let walnut = NSColor(srgbRed: 0.40, green: 0.28, blue: 0.19, alpha: 1)
        static let oak = NSColor(srgbRed: 0.62, green: 0.46, blue: 0.29, alpha: 1)
        static let birch = NSColor(srgbRed: 0.83, green: 0.74, blue: 0.58, alpha: 1)
        static let ebony = NSColor(srgbRed: 0.21, green: 0.20, blue: 0.21, alpha: 1)
        static let chalk = NSColor(srgbRed: 0.90, green: 0.88, blue: 0.84, alpha: 1)
        static let all = [walnut, oak, birch, ebony, chalk]
    }

    enum Fabric {
        static let linen = NSColor(srgbRed: 0.88, green: 0.86, blue: 0.80, alpha: 1)
        static let sage = NSColor(srgbRed: 0.52, green: 0.62, blue: 0.49, alpha: 1)
        static let coral = NSColor(srgbRed: 0.84, green: 0.45, blue: 0.38, alpha: 1)
        static let navy = NSColor(srgbRed: 0.24, green: 0.30, blue: 0.43, alpha: 1)
        static let mustard = NSColor(srgbRed: 0.82, green: 0.66, blue: 0.32, alpha: 1)
        static let plum = NSColor(srgbRed: 0.45, green: 0.33, blue: 0.44, alpha: 1)
        static let slate = NSColor(srgbRed: 0.55, green: 0.57, blue: 0.60, alpha: 1)
        static let teal = NSColor(srgbRed: 0.29, green: 0.53, blue: 0.53, alpha: 1)
        static let all = [linen, sage, coral, navy, mustard, plum, slate, teal]
    }

    enum Metal {
        static let brass = NSColor(srgbRed: 0.76, green: 0.62, blue: 0.33, alpha: 1)
        static let steel = NSColor(srgbRed: 0.70, green: 0.72, blue: 0.75, alpha: 1)
        static let graphite = NSColor(srgbRed: 0.19, green: 0.19, blue: 0.21, alpha: 1)
        static let copper = NSColor(srgbRed: 0.71, green: 0.45, blue: 0.32, alpha: 1)
        static let all = [brass, steel, graphite, copper]
    }

    enum Glow {
        static let warm = NSColor(srgbRed: 1.00, green: 0.86, blue: 0.62, alpha: 1)
        static let cool = NSColor(srgbRed: 0.72, green: 0.86, blue: 1.00, alpha: 1)
        static let pink = NSColor(srgbRed: 1.00, green: 0.55, blue: 0.72, alpha: 1)
        static let mint = NSColor(srgbRed: 0.60, green: 1.00, blue: 0.84, alpha: 1)
        static let screen = NSColor(srgbRed: 0.34, green: 0.52, blue: 0.72, alpha: 1)
        static let all = [warm, cool, pink, mint, screen]
    }

    // MARK: - 确定性随机

    /// 一个稳定的整数散列。同一个 seed + salt 永远得到同一个值 ——
    /// 家具重建时不能换配色，否则玩家拖一下家具颜色就变了。
    static func hash(_ seed: UInt32, _ salt: UInt32) -> UInt32 {
        var x = seed &* 2_654_435_761 &+ salt &* 40_503 &+ 0x9E37_79B9
        x ^= x >> 15
        x = x &* 2_246_822_519
        x ^= x >> 13
        x = x &* 3_266_489_917
        x ^= x >> 16
        return x
    }

    /// 0..1 的确定性小数。
    static func unit(_ seed: UInt32, _ salt: UInt32) -> Double {
        Double(hash(seed, salt) % 10_000) / 10_000.0
    }

    static func pick<T>(_ list: [T], _ seed: UInt32, _ salt: UInt32) -> T {
        let index = Int(hash(seed, salt) % UInt32(list.count))
        return list[index]
    }

    /// 在 `[low, high]` 之间取一个确定性的值。
    static func span(_ low: Double, _ high: Double, _ seed: UInt32, _ salt: UInt32) -> Double {
        low + (high - low) * unit(seed, salt)
    }

    // MARK: - 几何辅助

    static func material(
        _ color: NSColor,
        roughness: CGFloat = 0.78,
        metalness: CGFloat = 0
    ) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.roughness.contents = roughness
        material.metalness.contents = metalness
        return material
    }

    /// 自发光材质。灯具和屏幕用 —— 房间是暖光环境，不给一点 emission 会像块黑砖。
    static func emissive(_ color: NSColor, intensity: CGFloat = 0.55) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.emission.contents = color.withAlphaComponent(intensity)
        material.roughness.contents = 0.4
        return material
    }

    static func box(
        _ width: CGFloat,
        _ height: CGFloat,
        _ depth: CGFloat,
        _ material: SCNMaterial,
        chamfer: CGFloat? = nil
    ) -> SCNNode {
        let radius = chamfer ?? min(0.012, min(width, min(height, depth)) * 0.18)
        let geometry = SCNBox(
            width: max(width, 0.002),
            height: max(height, 0.002),
            length: max(depth, 0.002),
            chamferRadius: max(0, radius)
        )
        geometry.firstMaterial = material
        let node = SCNNode(geometry: geometry)
        node.castsShadow = true
        return node
    }

    static func cylinder(_ radius: CGFloat, _ height: CGFloat, _ material: SCNMaterial) -> SCNNode {
        let geometry = SCNCylinder(radius: max(radius, 0.002), height: max(height, 0.002))
        geometry.firstMaterial = material
        geometry.radialSegmentCount = 20
        let node = SCNNode(geometry: geometry)
        node.castsShadow = true
        return node
    }

    static func cone(_ radius: CGFloat, _ height: CGFloat, _ material: SCNMaterial) -> SCNNode {
        let geometry = SCNCone(topRadius: radius * 0.55, bottomRadius: radius, height: max(height, 0.004))
        geometry.firstMaterial = material
        geometry.radialSegmentCount = 20
        let node = SCNNode(geometry: geometry)
        node.castsShadow = true
        return node
    }

    static func sphere(_ radius: CGFloat, _ material: SCNMaterial) -> SCNNode {
        let geometry = SCNSphere(radius: max(radius, 0.004))
        geometry.firstMaterial = material
        geometry.segmentCount = 16
        let node = SCNNode(geometry: geometry)
        node.castsShadow = true
        return node
    }

    static func torus(_ ring: CGFloat, _ pipe: CGFloat, _ material: SCNMaterial) -> SCNNode {
        let geometry = SCNTorus(ringRadius: max(ring, 0.01), pipeRadius: max(pipe, 0.002))
        geometry.firstMaterial = material
        geometry.ringSegmentCount = 28
        geometry.pipeSegmentCount = 10
        let node = SCNNode(geometry: geometry)
        node.castsShadow = true
        return node
    }

    @discardableResult
    static func at(_ node: SCNNode, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> SCNNode {
        node.position = SCNVector3(x, y, z)
        return node
    }

    /// 四条腿。`inset` 是腿中心离边缘的距离。
    static func legs(
        into parent: SCNNode,
        width: CGFloat,
        depth: CGFloat,
        height: CGFloat,
        thickness: CGFloat,
        material: SCNMaterial,
        inset: CGFloat = 0.06,
        round: Bool = false
    ) {
        let dx = width / 2 - inset - thickness / 2
        let dz = depth / 2 - inset - thickness / 2
        for sx in [-1.0, 1.0] {
            for sz in [-1.0, 1.0] {
                let leg = round
                    ? cylinder(thickness / 2, height, material)
                    : box(thickness, height, thickness, material)
                at(leg, CGFloat(sx) * dx, height / 2, CGFloat(sz) * dz)
                parent.addChildNode(leg)
            }
        }
    }

    /// 门板上的把手。竖向细条，木色深一档。
    static func handle(
        into parent: SCNNode,
        at point: SCNVector3,
        vertical: Bool,
        material: SCNMaterial
    ) {
        let bar = vertical
            ? box(0.016, 0.14, 0.02, material)
            : box(0.14, 0.016, 0.02, material)
        bar.position = point
        parent.addChildNode(bar)
    }
}
