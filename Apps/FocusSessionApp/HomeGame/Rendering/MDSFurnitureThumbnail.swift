import AppKit
import SceneKit
import SwiftUI

/// 家具库的缩略图：把 `MDSFurnitureArt` 生成的节点离屏渲染成小图。
///
/// 为什么不用现成的 `FurnitureRenderer.thumbnail`：那是给小屋原生 20 件手绘家具用的
/// 二维精灵图。复刻来的 2018 件本来就是三维节点，再走一遍像素绘制等于重画一遍，
/// 而且画出来一定和屋里摆的不是同一个东西。这里直接用同一个 `MDSFurnitureArt.node`
/// 渲染，**库里看到的就是摆进屋里会得到的那个模型**。
///
/// 渲染在单条后台串行队列上跑：SceneKit 的 `SCNRenderer` 可以离屏用，但材质是跨线程
/// 共享的（`MDSFurnitureArt.materialCache`），串行化最省心。缩略图 128px，
/// 一件几毫秒，滚动时一张张补上来，不会卡住列表。
enum MDSFurnitureThumbnail {
    /// 缩略图像素尺寸。做成宽幅而不是正方形：卡片是横向的，
    /// 方形图在卡片里两边会各空出一大截，家具反而显小。
    /// 比例按卡片实际可用宽度（约 132pt）比高度（74pt）来定。
    private static let pixelWidth = 240
    private static let pixelHeight = 140
    private static let aspect = Double(pixelWidth) / Double(pixelHeight)

    /// `NSCache` 本身线程安全，但类型没标 `Sendable`；包一层，`@unchecked` 有依据。
    private final class ThumbnailCache: @unchecked Sendable {
        private let storage: NSCache<NSString, NSImage> = {
            let cache = NSCache<NSString, NSImage>()
            cache.countLimit = 800
            return cache
        }()

        func image(for itemID: String) -> NSImage? {
            storage.object(forKey: itemID as NSString)
        }

        func store(_ image: NSImage, for itemID: String) {
            storage.setObject(image, forKey: itemID as NSString)
        }
    }

    private static let cache = ThumbnailCache()

    private static let queue: DispatchQueue = {
        let queue = DispatchQueue(label: "todayfocus.mds.thumbnail", qos: .utility)
        return queue
    }()

    /// 已经拿到的直接返回，省掉一次 async 往返。
    static func cached(_ itemID: String) -> NSImage? {
        cache.image(for: itemID)
    }

    static func load(_ itemID: String) async -> NSImage? {
        if let hit = cached(itemID) { return hit }
        return await withCheckedContinuation { continuation in
            queue.async {
                if let hit = cache.image(for: itemID) {
                    continuation.resume(returning: hit)
                    return
                }
                let image = render(itemID)
                if let image {
                    cache.store(image, for: itemID)
                }
                continuation.resume(returning: image)
            }
        }
    }

    // MARK: - 渲染

    private static func render(_ itemID: String) -> NSImage? {
        let model: SCNNode
        if let mdsNode = MDSFurnitureArt.node(for: itemID, tint: nil) {
            model = mdsNode
        } else if let definition = RoomCatalog.definition(id: itemID) {
            model = RoomItemArt.node(for: RoomPlacement(itemID: itemID, x: 0, z: 0), definition: definition)
        } else {
            return nil
        }
        guard let bounds = worldBounds(of: model) else { return nil }

        // SCNVector3 在 macOS 上是 CGFloat，全程用 Double 算，避免混合类型把
        // 类型检查器拖爆（这一步之前就是被表达式复杂度卡住的）。
        let minX = Double(bounds.min.x), maxX = Double(bounds.max.x)
        let minY = Double(bounds.min.y), maxY = Double(bounds.max.y)
        let minZ = Double(bounds.min.z), maxZ = Double(bounds.max.z)
        let center = SCNVector3(
            CGFloat((minX + maxX) / 2),
            CGFloat((minY + maxY) / 2),
            CGFloat((minZ + maxZ) / 2)
        )
        let cx = (minX + maxX) / 2
        let cy = (minY + maxY) / 2
        let cz = (minZ + maxZ) / 2
        let dx = maxX - minX
        let dy = maxY - minY
        let dz = maxZ - minZ

        // 取景分三种情形，因为同一套等距角度不可能把三种东西都拍清楚：
        //
        // 1. 竖直薄板（画、海报、隔断、玻璃墙）：厚度不到另外两轴的 10%。
        //    等距斜看会把它压成一条边，画心完全看不见 —— 改成正面看。
        // 2. 水平薄片（地毯、地垫）：高度不到长宽的 16%，同理压成一条线，
        //    改成俯视，并且把方位角摆正（45° 斜角会把长方地毯转成菱形，
        //    既看不出长宽比，又白白浪费一半面积）。
        // 3. 其余家具：保持屋里那个等距角度，玩家一眼能把缩略图和实际摆放对上。
        let thinZ = dz <= 0.08 && dz <= 0.10 * Swift.max(dx, dy)
        let thinX = dx <= 0.08 && dx <= 0.10 * Swift.max(dy, dz)
        let isPanel = dy >= 0.25 && (thinX != thinZ)
        let isFlat = dy <= Swift.max(dx, dz) * 0.16

        let ux: Double
        let uy: Double
        let uz: Double
        if isPanel && thinZ {
            (ux, uy, uz) = (0.0, 0.16, 1.0)
        } else if isPanel {
            (ux, uy, uz) = (1.0, 0.16, 0.0)
        } else if isFlat {
            (ux, uy, uz) = (0.0, 1.90, 0.95)
        } else {
            (ux, uy, uz) = (0.92, 0.78, 1.0)
        }

        // 相机基向量：先定朝向，再推出屏幕右/上两个方向。
        let viewLength = (ux * ux + uy * uy + uz * uz).squareRoot()
        let fx = -ux / viewLength
        let fy = -uy / viewLength
        let fz = -uz / viewLength

        // right = forward × 世界上方
        let rawRX = -fz
        let rawRZ = fx
        let rightLength = (rawRX * rawRX + rawRZ * rawRZ).squareRoot()
        let rx = rawRX / rightLength
        let rz = rawRZ / rightLength

        // up = right × forward
        let upX = -rz * fy
        let upY = rz * fx - rx * fz
        let upZ = rx * fy

        // 把包围盒 8 个角点投到屏幕平面上，量出真正需要的半宽 / 半高。
        // 之前用「外接球半径」兜底，任何朝向都不切边，但长条家具会缩成一小团
        // ——实测只占卡片面积一成。精确拟合之后，同一个视角仍然统一，
        // 填充率却能到八九成。
        var halfWidth = 0.0
        var halfHeight = 0.0
        for xi in 0...1 {
            for yi in 0...1 {
                for zi in 0...1 {
                    let px = (xi == 0 ? minX : maxX) - cx
                    let py = (yi == 0 ? minY : maxY) - cy
                    let pz = (zi == 0 ? minZ : maxZ) - cz
                    halfWidth = Swift.max(halfWidth, abs(px * rx + pz * rz))
                    halfHeight = Swift.max(halfHeight, abs(px * upX + py * upY + pz * upZ))
                }
            }
        }
        let extent = Swift.max(halfWidth, halfHeight, 0.005)

        let scene = SCNScene()
        scene.background.contents = NSColor.clear
        scene.rootNode.addChildNode(model)

        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        // `orthographicScale` 管的是纵向半高，横向是它乘上画幅比。
        // 宽幅图里长条家具是横着撑满的，所以纵向需求要除以画幅比再比一次。
        // 1.10 是留给抗锯齿的余量；再大就会重新出现大片空白。
        let verticalNeed = Swift.max(halfHeight, halfWidth / aspect)
        camera.orthographicScale = verticalNeed * 1.10
        camera.zNear = 0.001
        camera.zFar = extent * 40

        let cameraNode = SCNNode()
        cameraNode.camera = camera
        // 和屋里一致的等距方向，玩家一眼能把缩略图和实际摆放对上。
        let distance = extent * 8
        cameraNode.position = SCNVector3(
            CGFloat(cx + ux / viewLength * distance),
            CGFloat(cy + uy / viewLength * distance),
            CGFloat(cz + uz / viewLength * distance)
        )
        cameraNode.look(at: center, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        scene.rootNode.addChildNode(cameraNode)

        addLights(to: scene)

        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = scene
        renderer.pointOfView = cameraNode
        renderer.autoenablesDefaultLighting = false

        return renderer.snapshot(
            atTime: 0,
            with: CGSize(width: CGFloat(pixelWidth), height: CGFloat(pixelHeight)),
            antialiasingMode: .multisampling4X
        )
    }

    private static func addLights(to scene: SCNScene) {
        scene.lightingEnvironment.contents = MDSStudioEnvironment.sharedTexture
        scene.lightingEnvironment.intensity = 0.85

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 340
        ambient.light?.color = NSColor(srgbRed: 0.94, green: 0.92, blue: 0.88, alpha: 1)
        scene.rootNode.addChildNode(ambient)

        // 主光从左上打下来，和房间里的窗口方向一致。
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 680
        key.light?.color = NSColor(srgbRed: 1.0, green: 0.96, blue: 0.90, alpha: 1)
        key.light?.castsShadow = false
        key.eulerAngles = SCNVector3(-CGFloat.pi / 3.8, -CGFloat.pi / 4.5, 0)
        scene.rootNode.addChildNode(key)

        // 右下柔和补光，凸显侧面轮廓与棱角过渡。
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .directional
        fill.light?.intensity = 260
        fill.light?.color = NSColor(srgbRed: 0.76, green: 0.82, blue: 0.92, alpha: 1)
        fill.eulerAngles = SCNVector3(CGFloat.pi / 3.2, CGFloat.pi / 3.5, 0)
        scene.rootNode.addChildNode(fill)
    }

    /// 节点自身的 `boundingBox` 不含子节点，所以逐个子节点取包围盒再合到世界坐标。
    private static func worldBounds(
        of node: SCNNode
    ) -> (min: SCNVector3, max: SCNVector3)? {
        var minBound = SCNVector3(Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude)
        var maxBound = SCNVector3(-Float.greatestFiniteMagnitude, -Float.greatestFiniteMagnitude, -Float.greatestFiniteMagnitude)
        var found = false

        node.enumerateChildNodes { child, _ in
            guard child.geometry != nil else { return }
            let (localMin, localMax) = child.boundingBox
            for xi in 0...1 {
                for yi in 0...1 {
                    for zi in 0...1 {
                        let corner = SCNVector3(
                            xi == 0 ? localMin.x : localMax.x,
                            yi == 0 ? localMin.y : localMax.y,
                            zi == 0 ? localMin.z : localMax.z
                        )
                        let world = child.convertPosition(corner, to: nil)
                        minBound = SCNVector3(
                            Swift.min(minBound.x, world.x),
                            Swift.min(minBound.y, world.y),
                            Swift.min(minBound.z, world.z)
                        )
                        maxBound = SCNVector3(
                            Swift.max(maxBound.x, world.x),
                            Swift.max(maxBound.y, world.y),
                            Swift.max(maxBound.z, world.z)
                        )
                        found = true
                    }
                }
            }
        }
        return found ? (minBound, maxBound) : nil
    }
}

/// 家具库卡片上方的模型预览。没渲染好之前显示一个立方体占位，不会跳版。
struct MDSFurnitureThumbnailView: View {
    let itemID: String
    /// 预览高度。宽度跟着卡片走 —— 卡片是横向的，铺满才有「货架」的感觉。
    var height: CGFloat = 76

    @State private var image: NSImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(HomePalette.cream.swiftUIColor.opacity(0.05))

            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(1)
            } else {
                Image(systemName: "shippingbox")
                    .font(.system(size: height * 0.26, weight: .light))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.18))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .task(id: itemID) {
            if let hit = MDSFurnitureThumbnail.cached(itemID) {
                image = hit
                return
            }
            image = await MDSFurnitureThumbnail.load(itemID)
        }
    }
}
