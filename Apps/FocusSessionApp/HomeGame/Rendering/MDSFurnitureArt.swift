import AppKit
import Foundation
import SceneKit

/// 温暖工作室环境反射贴图（供 PBR 材质提取柔和天光与地面漫反射，杜绝金属/高光面发黑或死白）。
enum MDSStudioEnvironment {
    static let sharedTexture: NSImage = {
        let size = CGSize(width: 256, height: 128)
        let image = NSImage(size: size)
        image.lockFocus()
        if let ctx = NSGraphicsContext.current?.cgContext {
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let colors = [
                CGColor(srgbRed: 0.99, green: 0.96, blue: 0.90, alpha: 1.0),
                CGColor(srgbRed: 0.94, green: 0.89, blue: 0.82, alpha: 1.0),
                CGColor(srgbRed: 0.78, green: 0.69, blue: 0.58, alpha: 1.0),
                CGColor(srgbRed: 0.56, green: 0.45, blue: 0.35, alpha: 1.0)
            ] as CFArray
            if let gradient = CGGradient(
                colorsSpace: colorSpace,
                colors: colors,
                locations: [0.0, 0.48, 0.78, 1.0]
            ) {
                ctx.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: size.height),
                    end: CGPoint(x: 0, y: 0),
                    options: []
                )
            }
            // 顶部柔光箱高光带
            ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.98, blue: 0.94, alpha: 0.45))
            ctx.fillEllipse(in: CGRect(x: 48, y: 78, width: 160, height: 36))
        }
        image.unlockFocus()
        return image
    }()
}

/// 一件从原版模型还原出来的家具部件。
///
/// 数据来自 `MDSFurnitureGeometry`（由 `Tools/room-assets/extract_furniture.py`
/// 从本机 MDS 安装包的网格顶点拟合而来），不是按族套模板。
/// 所以同是床，`Cozy bed` 有床架、侧梁、两个枕头，`Canopy_bed` 有四根立柱和顶篷，
/// `Loft bed` 有高架和下面的书桌 —— 每件都来自它自己的模型。
struct MDSFurniturePart: Sendable {
    enum Shape: UInt8 {
        case box = 0
        case cylinder = 1
        case cone = 2
        case sphere = 3
    }

    let shape: Shape
    /// 圆柱/圆台的轴向：0 = X，1 = Y，2 = Z。
    let axis: Int
    /// 部件中心，房间坐标（米），原点在模型自身的枢轴上。
    let center: SIMD3<Float>
    /// 部件外廓尺寸（米）。
    let size: SIMD3<Float>
    /// 已经是 sRGB 的基色。原版材质是线性色，提取时已转换过。
    let color: SIMD3<Float>
}

/// 逐件家具造型数据仓库。
///
/// 只在第一次用到时解码，之后常驻。2018 件约 4 万个部件，
/// 解成结构体后约 2MB —— 比把网格顶点搬进来（上百 MB）省一个数量级。
enum MDSFurnitureGeometry {
    /// id → 部件列表。
    private static let store: [String: [MDSFurniturePart]] = decodeAll()

    static func parts(for itemID: String) -> [MDSFurniturePart]? {
        guard let parts = store[itemID], !parts.isEmpty else { return nil }
        return parts
    }

    static var itemCount: Int { store.count }

    static var partCount: Int {
        store.values.reduce(0) { $0 + $1.count }
    }

    private static func decodeAll() -> [String: [MDSFurniturePart]] {
        guard
            let data = Data(
                base64Encoded: MDSFurnitureGeometryData.payloadBase64,
                options: [.ignoreUnknownCharacters]
            )
        else {
            return [:]
        }
        var result: [String: [MDSFurniturePart]] = [:]
        result.reserveCapacity(MDSFurnitureGeometryData.itemIDs.count)

        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            var offset = 0
            let total = data.count

            for id in MDSFurnitureGeometryData.itemIDs {
                guard offset + 2 <= total else { break }
                let count = Int(base[offset]) | (Int(base[offset + 1]) << 8)
                offset += 2

                var parts: [MDSFurniturePart] = []
                parts.reserveCapacity(count)
                for _ in 0..<count {
                    guard offset + 16 <= total else { break }
                    let shapeAndAxis = base[offset]
                    let cx = int16(base, offset + 1)
                    let cy = int16(base, offset + 3)
                    let cz = int16(base, offset + 5)
                    let sx = uint16(base, offset + 7)
                    let sy = uint16(base, offset + 9)
                    let sz = uint16(base, offset + 11)
                    let r = base[offset + 13]
                    let g = base[offset + 14]
                    let b = base[offset + 15]
                    offset += 16

                    parts.append(
                        MDSFurniturePart(
                            shape: MDSFurniturePart.Shape(rawValue: shapeAndAxis & 0x0F) ?? .box,
                            axis: Int((shapeAndAxis >> 4) & 0x0F),
                            center: SIMD3(
                                Float(cx) / 1000,
                                Float(cy) / 1000,
                                Float(cz) / 1000
                            ),
                            size: SIMD3(
                                Float(sx) / 1000,
                                Float(sy) / 1000,
                                Float(sz) / 1000
                            ),
                            color: SIMD3(
                                Float(r) / 255,
                                Float(g) / 255,
                                Float(b) / 255
                            )
                        )
                    )
                }
                if !parts.isEmpty {
                    result[id] = parts
                }
            }
        }
        return result
    }

    private static func int16(_ base: UnsafePointer<UInt8>, _ offset: Int) -> Int16 {
        let value = UInt16(base[offset]) | (UInt16(base[offset + 1]) << 8)
        return Int16(bitPattern: value)
    }

    private static func uint16(_ base: UnsafePointer<UInt8>, _ offset: Int) -> UInt16 {
        UInt16(base[offset]) | (UInt16(base[offset + 1]) << 8)
    }
}

/// 真实 3D 网格数据包仓库（读取 `MDSFurnitureMeshes.bin`）。
///
/// 采用 `mappedIfSafe` 内存映射文件 + 按需单件解压（Raw Deflate `.zlib`）：
/// - 启动阶段只解析头部目录表（2018 条索引，约 40KB），**常驻内存为 0**；
/// - 只有当某件家具真正摆进房间或在家具库缩略图里滚到可见区时，才按偏移切片解压那一小块（几 KB～几十 KB，耗时 <0.3ms）；
/// - 解码后的顶点/法线/子网格结构缓存在 `NSCache` 中，同款家具重复摆放或换色无需二次解压。
enum MDSFurnitureMeshes {
    struct SubmeshDescriptor: Sendable {
        let color: SIMD3<Float>
        let alpha: Float
        let roughness: Float
        let metalness: Float
        let emission: Float
        let triangleCount: Int
        let indexData: Data
        let bytesPerIndex: Int
    }

    final class DecodedMesh: @unchecked Sendable {
        let vertexCount: Int
        let minBound: SIMD3<Float>
        let maxBound: SIMD3<Float>
        let vertexSource: SCNGeometrySource
        let normalSource: SCNGeometrySource
        let colorSource: SCNGeometrySource
        let elements: [SCNGeometryElement]
        let submeshes: [SubmeshDescriptor]

        init(
            vertexCount: Int,
            minBound: SIMD3<Float>,
            maxBound: SIMD3<Float>,
            vertexSource: SCNGeometrySource,
            normalSource: SCNGeometrySource,
            colorSource: SCNGeometrySource,
            elements: [SCNGeometryElement],
            submeshes: [SubmeshDescriptor]
        ) {
            self.vertexCount = vertexCount
            self.minBound = minBound
            self.maxBound = maxBound
            self.vertexSource = vertexSource
            self.normalSource = normalSource
            self.colorSource = colorSource
            self.elements = elements
            self.submeshes = submeshes
        }
    }

    private struct Entry: Sendable {
        let offset: Int
        let compressedSize: Int
        let uncompressedSize: Int
    }

    private final class Archive: @unchecked Sendable {
        let fileData: Data
        let entries: [String: Entry]

        init?(url: URL) {
            guard
                let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
                data.count >= 12
            else {
                return nil
            }
            var parsed: [String: Entry] = [:]
            var ok = false
            data.withUnsafeBytes { raw in
                guard let base = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
                guard
                    base[0] == 0x4D, base[1] == 0x44, base[2] == 0x53, base[3] == 0x4D
                else { return }
                let version = Self.u32(base, 4)
                let count = Int(Self.u32(base, 8))
                guard version == 1, count > 0 else { return }

                parsed.reserveCapacity(count)
                var pos = 12
                let total = data.count
                for _ in 0..<count {
                    guard pos + 1 <= total else { return }
                    let idLen = Int(base[pos])
                    pos += 1
                    guard pos + idLen + 12 <= total else { return }
                    let idPtr = UnsafeBufferPointer(start: base.advanced(by: pos), count: idLen)
                    let itemID = String(decoding: idPtr, as: UTF8.self)
                    pos += idLen
                    let offset = Int(Self.u32(base, pos))
                    let compSize = Int(Self.u32(base, pos + 4))
                    let rawSize = Int(Self.u32(base, pos + 8))
                    pos += 12
                    parsed[itemID] = Entry(
                        offset: offset,
                        compressedSize: compSize,
                        uncompressedSize: rawSize
                    )
                }
                ok = true
            }
            guard ok else { return nil }
            self.fileData = data
            self.entries = parsed
        }

        private static func u32(_ base: UnsafePointer<UInt8>, _ off: Int) -> UInt32 {
            UInt32(base[off])
                | (UInt32(base[off + 1]) << 8)
                | (UInt32(base[off + 2]) << 16)
                | (UInt32(base[off + 3]) << 24)
        }
    }

    private final class MeshCache: @unchecked Sendable {
        private let cache: NSCache<NSString, DecodedMesh> = {
            let c = NSCache<NSString, DecodedMesh>()
            c.countLimit = 256
            return c
        }()

        func mesh(for id: String) -> DecodedMesh? {
            cache.object(forKey: id as NSString)
        }

        func store(_ mesh: DecodedMesh, for id: String) {
            cache.setObject(mesh, forKey: id as NSString)
        }
    }

    private static let archive: Archive? = {
        if let bundleURL = Bundle.main.url(forResource: "MDSFurnitureMeshes", withExtension: "bin"),
           let loaded = Archive(url: bundleURL) {
            return loaded
        }
        // 单元测试或开发态直接从源码树读取
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/MDSFurnitureMeshes.bin")
        return Archive(url: sourceURL)
    }()

    private static let cache = MeshCache()

    static var itemCount: Int {
        archive?.entries.count ?? 0
    }

    static func hasMesh(for itemID: String) -> Bool {
        archive?.entries[itemID] != nil
    }

    static func mesh(for itemID: String) -> DecodedMesh? {
        if let hit = cache.mesh(for: itemID) {
            return hit
        }
        guard
            let archive,
            let entry = archive.entries[itemID],
            entry.offset + entry.compressedSize <= archive.fileData.count
        else {
            return nil
        }
        let compressed = archive.fileData.subdata(in: entry.offset ..< (entry.offset + entry.compressedSize))
        guard
            let raw = try? (compressed as NSData).decompressed(using: .zlib) as Data,
            raw.count >= 32
        else {
            return nil
        }
        guard let decoded = decodePayload(raw) else { return nil }
        cache.store(decoded, for: itemID)
        return decoded
    }

    private static func decodePayload(_ raw: Data) -> DecodedMesh? {
        raw.withUnsafeBytes { buf -> DecodedMesh? in
            guard let base = buf.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return nil }
            let total = raw.count
            guard total >= 32 else { return nil }

            let minX = f32(base, 0)
            let minY = f32(base, 4)
            let minZ = f32(base, 8)
            let spanX = f32(base, 12)
            let spanY = f32(base, 16)
            let spanZ = f32(base, 20)
            let vertexCount = Int(u32(base, 24))
            let submeshCount = Int(u16(base, 28))
            let indexBytes = Int(base[30])
            guard vertexCount > 0, submeshCount > 0, (indexBytes == 2 || indexBytes == 4) else {
                return nil
            }

            let posBytes = vertexCount * 6
            let normBytes = vertexCount * 3
            let normOffset = 32 + posBytes
            var cursor = normOffset + normBytes
            if cursor % 4 != 0 {
                cursor += 4 - (cursor % 4)
            }
            guard cursor <= total else { return nil }

            // 解码交错的 (px, py, pz, nx, ny, nz, cr, cg, cb, ca) Float32 缓冲区（40 字节/顶点）
            // 同时烘焙基于顶点法线与高度的柔和环境光遮蔽 (AO) 与半球天光冷暖过渡，
            // 让单色或低模表面也能清晰浮现折痕、软垫弧度与底部接触阴影。
            let stride = 40
            var interleaved = Data(count: vertexCount * stride)
            let inv65535: Float = 1.0 / 65535.0
            let inv127: Float = 1.0 / 127.0
            let safeSpanY: Float = max(spanY, 0.05)

            interleaved.withUnsafeMutableBytes { outBuf in
                guard let outFloats = outBuf.baseAddress?.assumingMemoryBound(to: Float.self) else { return }
                var pOff = 32
                var nOff = normOffset
                for i in 0..<vertexCount {
                    let qx = Float(u16(base, pOff))
                    let qy = Float(u16(base, pOff + 2))
                    let qz = Float(u16(base, pOff + 4))
                    pOff += 6

                    let qnx = Float(Int8(bitPattern: base[nOff]))
                    let qny = Float(Int8(bitPattern: base[nOff + 1]))
                    let qnz = Float(Int8(bitPattern: base[nOff + 2]))
                    nOff += 3

                    let px = minX + qx * inv65535 * spanX
                    let py = minY + qy * inv65535 * spanY
                    let pz = minZ + qz * inv65535 * spanZ

                    var nx = qnx * inv127
                    var ny = qny * inv127
                    var nz = qnz * inv127
                    let nLen = sqrt(nx * nx + ny * ny + nz * nz)
                    if nLen > 1e-4 {
                        nx /= nLen
                        ny /= nLen
                        nz /= nLen
                    } else {
                        ny = 1.0
                    }

                    // 归一化高度 [0, 1] 与柔和底部接触 AO
                    let hy = max(0.0, min(1.0, (py - minY) / safeSpanY))
                    let smoothH = hy * hy * (3.0 - 2.0 * hy)
                    let groundAO: Float = 0.82 + 0.18 * smoothH

                    // 半球漫反射权重：朝上受暖光提亮，朝下/缝隙自然压暗，侧向微调立体感
                    let hemi: Float = 0.90 + 0.11 * ny + 0.04 * nx + 0.05 * nz
                    let shade = max(0.68, min(1.08, groundAO * hemi))

                    // 亮部微暖、暗部微润，消除死板塑料感
                    let cr = min(1.0, shade * (1.0 + 0.025 * max(0, ny)))
                    let cg = min(1.0, shade * (1.0 + 0.010 * max(0, ny)))
                    let cb = min(1.0, shade * (1.0 + 0.020 * max(0, -ny)))

                    let dst = i * 10
                    outFloats[dst] = px
                    outFloats[dst + 1] = py
                    outFloats[dst + 2] = pz
                    outFloats[dst + 3] = nx
                    outFloats[dst + 4] = ny
                    outFloats[dst + 5] = nz
                    outFloats[dst + 6] = cr
                    outFloats[dst + 7] = cg
                    outFloats[dst + 8] = cb
                    outFloats[dst + 9] = 1.0
                }
            }

            let vertexSource = SCNGeometrySource(
                data: interleaved,
                semantic: .vertex,
                vectorCount: vertexCount,
                usesFloatComponents: true,
                componentsPerVector: 3,
                bytesPerComponent: 4,
                dataOffset: 0,
                dataStride: stride
            )
            let normalSource = SCNGeometrySource(
                data: interleaved,
                semantic: .normal,
                vectorCount: vertexCount,
                usesFloatComponents: true,
                componentsPerVector: 3,
                bytesPerComponent: 4,
                dataOffset: 12,
                dataStride: stride
            )
            let colorSource = SCNGeometrySource(
                data: interleaved,
                semantic: .color,
                vectorCount: vertexCount,
                usesFloatComponents: true,
                componentsPerVector: 4,
                bytesPerComponent: 4,
                dataOffset: 24,
                dataStride: stride
            )

            var elements: [SCNGeometryElement] = []
            var submeshes: [SubmeshDescriptor] = []
            elements.reserveCapacity(submeshCount)
            submeshes.reserveCapacity(submeshCount)

            for _ in 0..<submeshCount {
                guard cursor + 12 <= total else { break }
                let rRaw = Float(base[cursor]) / 255.0
                let gRaw = Float(base[cursor + 1]) / 255.0
                let bRaw = Float(base[cursor + 2]) / 255.0
                let a = Float(base[cursor + 3]) / 255.0
                let rough = Float(base[cursor + 4]) / 255.0
                let metal = Float(base[cursor + 5]) / 255.0
                let emis = Float(base[cursor + 6]) / 255.0
                let triCount = Int(u32(base, cursor + 8))
                cursor += 12

                // 还原 Unity 材质原始 sRGB 色彩（修正打包时二次 gamma 导致的发白褪色）
                let r = unbleach(rRaw)
                let g = unbleach(gRaw)
                let b = unbleach(bRaw)

                let idxByteLen = triCount * 3 * indexBytes
                guard triCount > 0, cursor + idxByteLen <= total else { break }
                let idxData = raw.subdata(in: cursor ..< (cursor + idxByteLen))
                cursor += idxByteLen
                if cursor % 4 != 0 {
                    cursor += 4 - (cursor % 4)
                }

                let element = SCNGeometryElement(
                    data: idxData,
                    primitiveType: .triangles,
                    primitiveCount: triCount,
                    bytesPerIndex: indexBytes
                )
                elements.append(element)
                submeshes.append(
                    SubmeshDescriptor(
                        color: SIMD3(r, g, b),
                        alpha: a,
                        roughness: rough,
                        metalness: metal,
                        emission: emis,
                        triangleCount: triCount,
                        indexData: idxData,
                        bytesPerIndex: indexBytes
                    )
                )
            }

            guard !elements.isEmpty else { return nil }
            return DecodedMesh(
                vertexCount: vertexCount,
                minBound: SIMD3(minX, minY, minZ),
                maxBound: SIMD3(minX + spanX, minY + spanY, minZ + spanZ),
                vertexSource: vertexSource,
                normalSource: normalSource,
                colorSource: colorSource,
                elements: elements,
                submeshes: submeshes
            )
        }
    }

    /// 保持高保真 sRGB 原生色彩，保护微反差与质感
    private static func unbleach(_ s: Float) -> Float {
        let clamped = max(0.0, min(1.0, s))
        return max(0.04, min(0.98, clamped))
    }

    private static func u16(_ base: UnsafePointer<UInt8>, _ off: Int) -> UInt16 {
        UInt16(base[off]) | (UInt16(base[off + 1]) << 8)
    }

    private static func u32(_ base: UnsafePointer<UInt8>, _ off: Int) -> UInt32 {
        UInt32(base[off])
            | (UInt32(base[off + 1]) << 8)
            | (UInt32(base[off + 2]) << 16)
            | (UInt32(base[off + 3]) << 24)
    }

    private static func f32(_ base: UnsafePointer<UInt8>, _ off: Int) -> Float {
        Float(bitPattern: u32(base, off))
    }
}

/// 把原版真实 3D 网格（或兜底部件列表）拼成 SceneKit 节点。
enum MDSFurnitureArt {
    /// 材质按颜色与属性缓存。2018 件家具一共几千种基色，
    /// 不缓存的话每次摆家具都要新建一堆 SCNMaterial。
    private final class MaterialCache: @unchecked Sendable {
        private let cache = NSCache<NSNumber, SCNMaterial>()

        func material(for key: NSNumber, make: () -> SCNMaterial) -> SCNMaterial {
            if let cached = cache.object(forKey: key) {
                return cached
            }
            let material = make()
            cache.setObject(material, forKey: key)
            return material
        }
    }

    private static let materialCache = MaterialCache()

    /// 将指定 MDS 真实 3D 模型按目标包围盒尺寸 (`width × height × depth`) 与挂点规则自适应缩放对齐。
    static func fittedNode(
        for mdsItemID: String,
        width targetW: Double,
        height targetH: Double,
        depth targetD: Double,
        surface: RoomSurfaceKind = .floor,
        tint: NSColor? = nil,
        rotateY: CGFloat = 0
    ) -> SCNNode? {
        guard
            let decoded = MDSFurnitureMeshes.mesh(for: mdsItemID),
            let rawNode = node(for: mdsItemID, tint: tint)
        else {
            return nil
        }

        var minB = decoded.minBound
        var maxB = decoded.maxBound
        if mdsItemID == "mds.bed.table" {
            minB = SIMD3<Float>(-0.26, 0.0, -0.14)
            maxB = SIMD3<Float>(0.26, 0.20, 0.14)
        }

        let span = maxB - minB
        let rawW = Double(max(span.x, 0.001))
        let rawH = Double(max(span.y, 0.001))
        let rawD = Double(max(span.z, 0.001))

        let swapped = abs(sin(rotateY)) > 0.707
        let effW = swapped ? rawD : rawW
        let effD = swapped ? rawW : rawD
        let effH = rawH

        let id = mdsItemID.lowercased()
        let isPropOrInstrument = id.contains("guitar")
            || id.contains("instrument")
            || id.contains("speaker")
            || id.contains("mic")
            || id.contains("cup")
            || id.contains("mug")
            || id.contains("plant")
            || id.contains("flower")
            || id.contains("cactus")
            || id.contains("tree")
            || id.contains("headphone")
            || id.contains("keyboard")
            || id.contains("mouse")
            || id.contains("kettle")
            || id.contains("bottle")
            || id.contains("shoe")
            || id.contains("plush")
            || id.contains("bear")
            || id.contains("statue")
            || id.contains("chair")

        var sx = CGFloat(targetW / effW)
        var sy = CGFloat(targetH / effH)
        var sz = CGFloat(targetD / effD)

        if isPropOrInstrument {
            let uniformScale = min(sx, min(sy, sz))
            sx = uniformScale
            sy = uniformScale
            sz = uniformScale
        } else {
            let minS = min(sx, min(sy, sz))
            let maxAllowed = minS * 2.2
            sx = min(sx, maxAllowed)
            sy = min(sy, maxAllowed)
            sz = min(sz, maxAllowed)
        }

        let container = SCNNode()
        container.name = "fitted.\(mdsItemID)"

        let scaleNode = SCNNode()
        scaleNode.name = "scaleNode"
        scaleNode.scale = SCNVector3(sx, sy, sz)
        container.addChildNode(scaleNode)

        let rotationNode = SCNNode()
        rotationNode.name = "rotationNode"
        rotationNode.eulerAngles = SCNVector3(0, rotateY, 0)
        scaleNode.addChildNode(rotationNode)

        let cx = CGFloat((minB.x + maxB.x) * 0.5)
        let cy = CGFloat((minB.y + maxB.y) * 0.5)
        let cz = CGFloat((minB.z + maxB.z) * 0.5)

        switch surface {
        case .floor:
            rawNode.position = SCNVector3(-cx, -CGFloat(minB.y), -cz)
        case .wall:
            rawNode.position = SCNVector3(-cx, -cy, -CGFloat(minB.z))
        case .ceiling:
            rawNode.position = SCNVector3(-cx, -CGFloat(maxB.y), -cz)
        }

        rotationNode.addChildNode(rawNode)
        return container
    }

    static func node(for itemID: String, tint: NSColor?) -> SCNNode? {
        // 优先加载 My Dream Setup 原版 3D 网格模型
        if let decoded = MDSFurnitureMeshes.mesh(for: itemID) {
            let root = SCNNode()
            root.name = "mds.\(itemID)"

            let geometry = SCNGeometry(
                sources: [decoded.vertexSource, decoded.normalSource, decoded.colorSource],
                elements: decoded.elements
            )
            let isAllAchromatic = decoded.submeshes.allSatisfy { sub in
                let maxC = max(sub.color.x, max(sub.color.y, sub.color.z))
                let minC = min(sub.color.x, min(sub.color.y, sub.color.z))
                return (maxC - minC) < 0.045
            }

            geometry.materials = decoded.submeshes.enumerated().map { index, sub in
                let baseColor = enhancedBaseColor(
                    sub.color,
                    itemID: itemID,
                    submeshIndex: index,
                    submeshCount: decoded.submeshes.count,
                    isAllAchromatic: isAllAchromatic
                )
                let color = tinted(baseColor, with: tint)
                let emissionValue: Float = {
                    if itemID.contains("fairy.lights") {
                        // 串灯灯泡（子网格 1）散发温馨柔和的星光微光（0.32），杜绝刺眼强光
                        return (index == 1) ? 0.32 : 0.0
                    }
                    return sub.emission
                }()
                return meshMaterial(
                    color: color,
                    alpha: sub.alpha,
                    roughness: sub.roughness,
                    metalness: sub.metalness,
                    emission: emissionValue
                )
            }

            let meshNode = SCNNode(geometry: geometry)
            meshNode.castsShadow = true
            root.addChildNode(meshNode)

            // 特殊模型修补：补全原版资源中遗漏的桌面/隔板等核心结构（如床上折叠小桌）
            patchMissingGeometryIfNeeded(itemID: itemID, root: root, tint: tint, bounds: (decoded.minBound, decoded.maxBound))

            return root
        }

        // 兜底：若二进制包不存在，退回部件拟合几何
        guard let parts = MDSFurnitureGeometry.parts(for: itemID) else { return nil }
        let root = SCNNode()
        root.name = "mds.\(itemID)"

        for part in parts {
            let color = tinted(part.color, with: tint)
            let material = material(for: color)
            let geometry = self.geometry(for: part)
            geometry.materials = [material]

            let node = SCNNode(geometry: geometry)
            node.position = SCNVector3(part.center.x, part.center.y, part.center.z)
            switch part.shape {
            case .cylinder, .cone:
                if part.axis == 0 {
                    node.eulerAngles = SCNVector3(0, 0, CGFloat.pi / 2)
                } else if part.axis == 2 {
                    node.eulerAngles = SCNVector3(CGFloat.pi / 2, 0, 0)
                }
            default:
                break
            }
            root.addChildNode(node)
        }
        return root
    }

    /// 针对原版中全白/全灰「待染色白模」赋予温润自然的品类默认配色，
    /// 并对自带彩色的材质适度提升饱和度与冷暖层次。
    private static func enhancedBaseColor(
        _ raw: SIMD3<Float>,
        itemID: String,
        submeshIndex: Int,
        submeshCount: Int,
        isAllAchromatic: Bool
    ) -> SIMD3<Float> {
        let lum = raw.x * 0.299 + raw.y * 0.587 + raw.z * 0.114
        let maxC = max(raw.x, max(raw.y, raw.z))
        let minC = min(raw.x, min(raw.y, raw.z))
        let sat = maxC > 1e-4 ? (maxC - minC) / maxC : 0

        if !isAllAchromatic {
            if sat >= 0.035 {
                // 自带色彩：适度提纯饱和度，防止灰蒙感
                let boost: Float = 1.15
                return SIMD3(
                    max(0.04, min(0.96, lum + (raw.x - lum) * boost)),
                    max(0.04, min(0.96, lum + (raw.y - lum) * boost)),
                    max(0.04, min(0.96, lum + (raw.z - lum) * boost))
                )
            } else {
                // 模型本身为彩色，当前部件是中性黑白灰（如金属支架、黑色螺丝、滑轮、银边），严禁强行覆盖
                return raw
            }
        }

        // 若整件家具在原版里是纯灰/纯白底模，按名称语义赋予自然高级配色
        let id = itemID.lowercased()
        if id == "mds.bed.table" {
            // 折叠小桌的原版腿部网格赋予哑光深灰金属质感，脚垫赋予橡胶黑
            if submeshIndex == 2 {
                return SIMD3(0.12, 0.12, 0.13) // 脚垫橡胶黑
            } else {
                return SIMD3(0.26, 0.27, 0.29) // 金属支架管
            }
        }

        if id.contains("fairy.lights") {
            if submeshIndex == 1 {
                return SIMD3(0.98, 0.93, 0.80) // 温暖柔和的星光暖白
            } else if submeshIndex == 0 {
                return SIMD3(0.80, 0.80, 0.82) // 垂挂细线浅淡灰银色
            } else {
                return SIMD3(0.88, 0.86, 0.84) // 墙面固定扣
            }
        }

        // 纯白模部件中若本身是深暗色（如底座、深色滚轮、金属脚），保留深色质感
        if lum < 0.16 {
            return SIMD3(0.14, 0.14, 0.16)
        }
        // 纯白模部件中极高光亮色（如纸张、镜面、灯罩），保留洁净高亮质感
        if lum > 0.88 {
            return SIMD3(0.94, 0.94, 0.95)
        }

        let palette: (primary: SIMD3<Float>, secondary: SIMD3<Float>)
        if id.contains("plant") || id.contains("flower") || id.contains("tree") || id.contains("bush") || id.contains("cactus") {
            palette = (SIMD3(0.28, 0.56, 0.30), SIMD3(0.68, 0.44, 0.32)) // 鲜活自然叶绿 + 暖陶土盆
        } else if id.contains("bean.bag") || id.contains("sofa") || id.contains("couch") || id.contains("armchair") || id.contains("pouf") {
            palette = (SIMD3(0.85, 0.54, 0.42), SIMD3(0.92, 0.88, 0.82)) // 暖陶暖织物 + 奶白细织
        } else if id.contains("desk") || id.contains("table") || id.contains("shelf") || id.contains("closet") || id.contains("wardrobe") || id.contains("cabinet") || id.contains("wooden") || id.contains("stand") {
            palette = (SIMD3(0.56, 0.42, 0.28), SIMD3(0.22, 0.23, 0.26)) // 经典实木暖橡/胡桃 + 哑光黑金属件
        } else if id.contains("bed") || id.contains("mattress") || id.contains("pillow") {
            palette = (SIMD3(0.94, 0.90, 0.85), SIMD3(0.64, 0.48, 0.34)) // 蓬松亚麻暖白 + 暖木床架
        } else if id.contains("pc") || id.contains("monitor") || id.contains("keyboard") || id.contains("mouse") || id.contains("speaker") || id.contains("mic") || id.contains("headphone") || id.contains("tv") || id.contains("console") {
            palette = (SIMD3(0.18, 0.20, 0.23), SIMD3(0.82, 0.84, 0.88)) // 质感曜黑金属/外壳 + 银灰高光边
        } else if id.contains("carpet") || id.contains("rug") || id.contains("mat") || id.contains("curtain") {
            palette = (SIMD3(0.88, 0.82, 0.72), SIMD3(0.68, 0.56, 0.46)) // 暖米织物 + 大地色花纹
        } else {
            palette = (SIMD3(0.86, 0.82, 0.76), SIMD3(0.52, 0.44, 0.36))
        }

        let target = (submeshCount > 1 && submeshIndex % 2 == 1) ? palette.secondary : palette.primary
        let factor = max(0.55, min(1.15, 0.62 + lum * 0.52))
        return SIMD3(
            max(0.05, min(0.95, target.x * factor)),
            max(0.05, min(0.95, target.y * factor)),
            max(0.05, min(0.95, target.z * factor))
        )
    }

    private static func meshMaterial(
        color: SIMD3<Float>,
        alpha: Float,
        roughness: Float,
        metalness: Float,
        emission: Float
    ) -> SCNMaterial {
        let key = packMaterialKey(
            color: color,
            alpha: alpha,
            roughness: roughness,
            metalness: metalness,
            emission: emission
        )
        return materialCache.material(for: NSNumber(value: key)) {
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.diffuse.contents = NSColor(
                srgbRed: CGFloat(color.x),
                green: CGFloat(color.y),
                blue: CGFloat(color.z),
                alpha: CGFloat(alpha)
            )
            // 适度收敛金属度与粗糙度区间，配合工作室环境贴图呈现温润真实物理质感
            material.roughness.contents = CGFloat(max(0.18, min(0.90, roughness * 0.85 + 0.08)))
            material.metalness.contents = CGFloat(max(0.0, min(0.65, metalness * 0.65)))
            if emission > 0.02 {
                material.emission.contents = NSColor(
                    srgbRed: CGFloat(color.x * emission),
                    green: CGFloat(color.y * emission),
                    blue: CGFloat(color.z * emission),
                    alpha: 1.0
                )
            } else {
                // 非发光体严禁虚假发光衬底，彻底恢复 PBR 深度阴影、环境光遮蔽与真实高光反差
                material.emission.contents = nil
            }
            if alpha < 0.96 {
                material.transparencyMode = .aOne
                material.writesToDepthBuffer = false
            }
            material.isDoubleSided = true
            return material
        }
    }

    private static func packMaterialKey(
        color: SIMD3<Float>,
        alpha: Float,
        roughness: Float,
        metalness: Float,
        emission: Float
    ) -> UInt64 {
        let r = UInt64(max(0, min(255, color.x * 255)))
        let g = UInt64(max(0, min(255, color.y * 255)))
        let b = UInt64(max(0, min(255, color.z * 255)))
        let a = UInt64(max(0, min(255, alpha * 255)))
        let ro = UInt64(max(0, min(255, roughness * 255)))
        let me = UInt64(max(0, min(255, metalness * 255)))
        let em = UInt64(max(0, min(255, emission * 255)))
        return (r << 48) | (g << 40) | (b << 32) | (a << 24) | (ro << 16) | (me << 8) | em
    }

    private static func geometry(for part: MDSFurniturePart) -> SCNGeometry {
        let w = CGFloat(part.size.x)
        let h = CGFloat(part.size.y)
        let d = CGFloat(part.size.z)

        switch part.shape {
        case .cylinder:
            let radius = max(0.002, min(w, d) / 2)
            let height = part.axis == 1 ? h : (part.axis == 0 ? w : d)
            return SCNCylinder(radius: radius, height: max(0.002, height))
        case .cone:
            let radius = max(0.002, min(w, d) / 2)
            let height = part.axis == 1 ? h : (part.axis == 0 ? w : d)
            return SCNCone(topRadius: 0, bottomRadius: radius, height: max(0.002, height))
        case .sphere:
            return SCNSphere(radius: max(0.004, max(w, max(h, d)) / 2))
        case .box:
            // 一律带一点倒角。原版家具几乎没有纯直角，
            // 倒角能把「一堆方块」和「一件家具」区分开。
            let chamfer = min(0.014, min(w, min(h, d)) * 0.18)
            return SCNBox(width: w, height: h, length: d, chamferRadius: chamfer)
        }
    }

    private static func material(for color: SIMD3<Float>) -> SCNMaterial {
        materialCache.material(for: NSNumber(value: pack(color))) {
            let material = SCNMaterial()
            material.lightingModel = .blinn
            material.diffuse.contents = NSColor(
                srgbRed: CGFloat(color.x),
                green: CGFloat(color.y),
                blue: CGFloat(color.z),
                alpha: 1
            )
            material.roughness.contents = 0.86
            material.specular.contents = NSColor(white: 0.06, alpha: 1)
            material.isDoubleSided = true
            return material
        }
    }

    private static func pack(_ color: SIMD3<Float>) -> UInt32 {
        let r = UInt32(max(0, min(255, color.x * 255)))
        let g = UInt32(max(0, min(255, color.y * 255)))
        let b = UInt32(max(0, min(255, color.z * 255)))
        return (r << 16) | (g << 8) | b
    }

    /// 玩家染色：只压暗/提亮基色，保留部件之间的明暗关系，
    /// 不会把整件家具刷成一块死板的纯色。
    private static func tinted(_ base: SIMD3<Float>, with tint: NSColor?) -> SIMD3<Float> {
        guard let tint else { return base }
        let rgb = tint.usingColorSpace(.sRGB) ?? tint
        let target = SIMD3(
            Float(rgb.redComponent),
            Float(rgb.greenComponent),
            Float(rgb.blueComponent)
        )
        let luminance = base.x * 0.299 + base.y * 0.587 + base.z * 0.114
        let factor = 0.55 + luminance * 0.9
        return SIMD3(
            min(1, target.x * factor),
            min(1, target.y * factor),
            min(1, target.z * factor)
        )
    }

    /// 针对原版 MDS 预制体中缺失或引用了外部未导出 Unity 原生 Primitive 的模型进行几何与结构修补
    private static func patchMissingGeometryIfNeeded(
        itemID: String,
        root: SCNNode,
        tint: NSColor?,
        bounds: (min: SIMD3<Float>, max: SIMD3<Float>)
    ) {
        if itemID == "mds.bed.table" {
            // 原版 MDS 预制体中床上折叠小桌的桌面是 Unity 默认 Plane_35 且被关闭，
            // 导致打包仅提取出了折叠金属腿。此处补全精细倒角实木桌面板、凹槽支架槽与水杯槽。
            let legTopY: Float = bounds.max.y // 0.184
            let boardThickness: CGFloat = 0.015
            let boardWidth: CGFloat = 0.52
            let boardDepth: CGFloat = 0.28
            let boardChamfer: CGFloat = 0.006

            // 1. 实木桌面板
            let topBoard = SCNBox(
                width: boardWidth,
                height: boardThickness,
                length: boardDepth,
                chamferRadius: boardChamfer
            )
            let woodBase = SIMD3<Float>(0.68, 0.52, 0.38)
            let woodColor = tinted(woodBase, with: tint)
            let woodMat = SCNMaterial()
            woodMat.lightingModel = .physicallyBased
            woodMat.diffuse.contents = NSColor(
                srgbRed: CGFloat(woodColor.x),
                green: CGFloat(woodColor.y),
                blue: CGFloat(woodColor.z),
                alpha: 1.0
            )
            woodMat.roughness.contents = 0.52
            woodMat.metalness.contents = 0.02
            topBoard.materials = [woodMat]

            let boardNode = SCNNode(geometry: topBoard)
            boardNode.name = "tabletop"
            boardNode.position = SCNVector3(0, CGFloat(legTopY) + boardThickness * 0.5 - 0.001, 0)
            boardNode.castsShadow = true
            root.addChildNode(boardNode)

            // 2. 平板/手机置物插槽（磨砂黑硅胶防滑内衬）
            let slotBox = SCNBox(width: 0.26, height: 0.004, length: 0.016, chamferRadius: 0.002)
            let darkInsertMat = SCNMaterial()
            darkInsertMat.lightingModel = .physicallyBased
            darkInsertMat.diffuse.contents = NSColor(srgbRed: 0.18, green: 0.19, blue: 0.21, alpha: 1.0)
            darkInsertMat.roughness.contents = 0.75
            darkInsertMat.metalness.contents = 0.0
            slotBox.materials = [darkInsertMat]

            let slotNode = SCNNode(geometry: slotBox)
            slotNode.name = "tablet_slot"
            slotNode.position = SCNVector3(0, CGFloat(legTopY) + boardThickness + 0.001, -0.065)
            root.addChildNode(slotNode)

            // 3. 嵌入式圆形水杯槽
            let cupCylinder = SCNCylinder(radius: 0.035, height: 0.004)
            cupCylinder.materials = [darkInsertMat]
            let cupNode = SCNNode(geometry: cupCylinder)
            cupNode.name = "cup_holder"
            cupNode.position = SCNVector3(0.18, CGFloat(legTopY) + boardThickness + 0.001, -0.065)
            root.addChildNode(cupNode)

            // 4. 底部金属连接滑轨 / 固定角件（增强机械结构真实感）
            let railBox = SCNBox(width: 0.018, height: 0.010, length: 0.22, chamferRadius: 0.002)
            let railMat = SCNMaterial()
            railMat.lightingModel = .physicallyBased
            railMat.diffuse.contents = NSColor(srgbRed: 0.24, green: 0.25, blue: 0.27, alpha: 1.0)
            railMat.roughness.contents = 0.42
            railMat.metalness.contents = 0.35
            railBox.materials = [railMat]

            let leftRail = SCNNode(geometry: railBox)
            leftRail.position = SCNVector3(-0.18, CGFloat(legTopY) - 0.003, 0)
            root.addChildNode(leftRail)

            let rightRail = SCNNode(geometry: railBox)
            rightRail.position = SCNVector3(0.18, CGFloat(legTopY) - 0.003, 0)
            root.addChildNode(rightRail)
        }
    }
}
