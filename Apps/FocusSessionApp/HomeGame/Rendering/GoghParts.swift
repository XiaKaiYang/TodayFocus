import AppKit
import Foundation
import SceneKit

// MARK: - gogh 换装零件
//
// 网格来自 Steam《gogh Focus with Your Avatar》导出的服装 OBJ，由
// `tmp/gogh_probe/build_gogh.py` 打包成 `GoghParts.bin`。
//
// 和 VRoid 零件最大的不同：**gogh 的 OBJ 里没有骨骼权重**（Unity 序列化导出
// 会丢掉 bindpose 信息）。所以权重是打包阶段离线算好的 —— 把 gogh 顶点映射到
// VRM 空间后，取最近的若干 VRM 素体顶点，按距离加权混合它们的 4 骨骼权重。
// 运行时这边拿到的就是已经算好的权重，直接建 `SCNSkinner` 即可。
//
// 坐标映射（见 `build_gogh.py` 的 KNOTS）：X/Z 统一缩放 + Y 分段线性，
// 七个地标是 脚底/踝/膝/裆/髋/肩/颈/头顶 —— 两个模型的腿长比例不同，
// 单一缩放没法同时对齐脚踝和肩膀。
//
// 版权：这些模型/贴图是 ambr 的资产，Steam 许可仅覆盖游戏内使用，
// 本工程内嵌仅限本机个人研究，不得再分发或商用。

enum GoghParts {

    /// 目录条目
    struct Item: Sendable {
        let part: String       // 零件 ID，形如 `g00001`
        let group: String      // top / bottom / shoes / socks / accessory
        let title: String      // 官方日文名
        let category: String   // tops / bottoms / shoes / socks / accessories / outer / onepiece
    }

    // MARK: 资源包

    private struct Entry {
        let offset: Int
        let size: Int
    }

    private final class Archive: @unchecked Sendable {
        let data: Data
        let entries: [String: Entry]

        init?(url: URL) {
            guard let d = try? Data(contentsOf: url, options: [.mappedIfSafe]), d.count >= 12 else {
                return nil
            }
            var parsed: [String: Entry] = [:]
            var ok = false
            d.withUnsafeBytes { raw in
                guard let base = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
                guard base[0] == 0x47, base[1] == 0x50, base[2] == 0x54, base[3] == 0x43 else { return }  // GPTC
                guard Self.u32(base, 4) == 1 else { return }
                let count = Int(Self.u32(base, 8))
                guard count > 0 else { return }

                parsed.reserveCapacity(count)
                var pos = 12
                let total = d.count
                for _ in 0 ..< count {
                    guard pos + 1 <= total else { return }
                    let idLen = Int(base[pos])
                    pos += 1
                    guard pos + idLen + 8 <= total else { return }
                    let id = String(decoding: UnsafeBufferPointer(start: base.advanced(by: pos), count: idLen),
                                    as: UTF8.self)
                    pos += idLen
                    let off = Int(Self.u32(base, pos))
                    let size = Int(Self.u32(base, pos + 4))
                    pos += 8
                    guard off + size <= total else { return }
                    parsed[id] = Entry(offset: off, size: size)
                }
                ok = true
            }
            guard ok else { return nil }
            data = d
            entries = parsed
        }

        private static func u32(_ base: UnsafePointer<UInt8>, _ off: Int) -> UInt32 {
            UInt32(base[off])
                | (UInt32(base[off + 1]) << 8)
                | (UInt32(base[off + 2]) << 16)
                | (UInt32(base[off + 3]) << 24)
        }

        func blob(_ id: String) -> Data? {
            guard let e = entries[id] else { return nil }
            return data.subdata(in: e.offset ..< e.offset + e.size)
        }
    }

    /// 源码树回退路径（编译期 `#filePath` 可能是相对路径）
    private static let sourceBinaryURL: URL = {
        let path = #filePath
        let fileURL = path.hasPrefix("/")
            ? URL(fileURLWithPath: path)
            : URL(fileURLWithPath: path, relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
        return fileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/GoghParts.bin")
    }()

    private static let archive: Archive? = {
        if let url = Bundle.main.url(forResource: "GoghParts", withExtension: "bin"),
           let a = Archive(url: url) {
            return a
        }
        return Archive(url: sourceBinaryURL)
    }()

    static var statusDescription: String {
        guard let a = archive else {
            return "GoghParts.bin 未找到或解析失败（源码树回退路径：\(sourceBinaryURL.path)）"
        }
        return "GoghParts.bin 已加载：\(a.entries.count) 个零件，\(a.data.count / 1024) KB"
    }

    // MARK: 目录

    private struct CatalogEntry: Decodable {
        let itemID: String
        let name: String
        let category: String
        let group: Int
    }

    /// gogh 类目编号 → 应用内的槽位
    private static func slot(forGroup g: Int) -> String {
        switch g {
        case 0, 100: return "top"        // 上衣 / 外套
        case 200: return "bottom"
        case 300: return "top"           // 连体裙：占上装槽，挂上后挤掉下装
        case 500: return "socks"
        case 600: return "shoes"
        default: return "accessory"      // 头饰 / 背包 / 耳饰 / 手腕 / 腰背
        }
    }

    static let items: [String: Item] = {
        guard let data = archive?.blob("__map__"),
              let raw = try? JSONDecoder().decode([String: CatalogEntry].self, from: data)
        else { return [:] }
        var out: [String: Item] = [:]
        out.reserveCapacity(raw.count)
        for (part, e) in raw {
            out["gogh_" + e.itemID] = Item(
                part: part,
                group: slot(forGroup: e.group),
                title: e.name,
                category: e.category
            )
        }
        return out
    }()

    static var itemCount: Int { items.count }

    static func item(forID id: String) -> Item? {
        items[id]
    }

    /// 连衣裙类（会挤掉下装）
    static func isOnePiece(_ id: String) -> Bool {
        items[id]?.category == "onepiece"
    }

    // MARK: 网格缓存

    private final class MeshCache: @unchecked Sendable {
        private let meshes: NSCache<NSString, VRoidParts.Mesh> = {
            let c = NSCache<NSString, VRoidParts.Mesh>()
            c.countLimit = 48
            return c
        }()
        private let textures: NSCache<NSString, NSImage> = {
            let c = NSCache<NSString, NSImage>()
            c.countLimit = 48
            return c
        }()

        func mesh(_ id: String) -> VRoidParts.Mesh? { meshes.object(forKey: id as NSString) }
        func store(_ m: VRoidParts.Mesh) { meshes.setObject(m, forKey: m.id as NSString) }
        func texture(_ id: String) -> NSImage? { textures.object(forKey: id as NSString) }
        func store(_ image: NSImage, id: String) { textures.setObject(image, forKey: id as NSString) }
    }

    private static let cache = MeshCache()

    static func mesh(forPart part: String) -> VRoidParts.Mesh? {
        if let hit = cache.mesh(part) { return hit }
        guard let data = archive?.blob(part) else { return nil }
        guard let built = decode(data, id: part) else { return nil }
        cache.store(built)
        return built
    }

    /// 零件贴图（albedo）。同一个 blob 里带着 PNG，第一次用时解成 NSImage。
    static func texture(forPart part: String) -> NSImage? {
        if let hit = cache.texture(part) { return hit }
        guard let data = archive?.blob(part), let png = texturePayload(in: data) else { return nil }
        guard let image = NSImage(data: png) else { return nil }
        cache.store(image, id: part)
        return image
    }

    /// 从 blob 尾部取贴图。放在解码路径外面，避免每次建网格都解一遍 PNG。
    private static func texturePayload(in data: Data) -> Data? {
        guard let meta = blobMeta(data), meta.hasTexture else { return nil }
        return data.subdata(in: meta.texOffset ..< meta.texOffset + meta.texLength)
    }

    // MARK: 解码

    private struct BlobMeta {
        let hasTexture: Bool
        let texOffset: Int
        let texLength: Int
    }

    private static func blobMeta(_ data: Data) -> BlobMeta? {
        var o = 0
        let n = data.count
        func need(_ k: Int) -> Bool { o + k <= n }
        func u8() -> UInt8? { readU8(data, &o) }
        func u16() -> UInt16? { readU16(data, &o) }
        func u32() -> UInt32? {
            guard need(4) else { return nil }
            let v = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: o, as: UInt32.self) }
            o += 4
            return UInt32(littleEndian: v)
        }

        guard let boneCount = u16() else { return nil }
        for _ in 0 ..< Int(boneCount) {
            guard let len = u8(), need(Int(len)) else { return nil }
            o += Int(len)
        }
        guard let vc = u32(), let tc = u32(), let iw = u8() else { return nil }
        let vertexCount = Int(vc)
        let triCount = Int(tc)
        let indexWidth = Int(iw)

        // 跳过顶点属性与索引，落到贴图头
        let skip = vertexCount * (3 + 3 + 2 + 4) * 4 + vertexCount * 4 * 2 + triCount * 3 * indexWidth
        guard need(skip) else { return nil }
        o += skip

        guard let has = u8(), let len = u32() else { return nil }
        let start = o
        guard need(Int(len)) else { return nil }
        return BlobMeta(hasTexture: has != 0, texOffset: start, texLength: Int(len))
    }

    private static func readU8(_ data: Data, _ o: inout Int) -> UInt8? {
        guard o + 1 <= data.count else { return nil }
        let v = data[o]
        o += 1
        return v
    }

    private static func readU16(_ data: Data, _ o: inout Int) -> UInt16? {
        guard o + 2 <= data.count else { return nil }
        let v = data.withUnsafeBytes { UInt16(littleEndian: $0.loadUnaligned(fromByteOffset: o, as: UInt16.self)) }
        o += 2
        return v
    }

    private static func decode(_ data: Data, id: String) -> VRoidParts.Mesh? {
        var o = 0
        let n = data.count

        func need(_ k: Int) -> Bool { o + k <= n }
        func u8() -> UInt8? { readU8(data, &o) }
        func u16() -> UInt16? { readU16(data, &o) }
        func u32() -> UInt32? {
            guard need(4) else { return nil }
            let v = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: o, as: UInt32.self) }
            o += 4
            return UInt32(littleEndian: v)
        }
        func f32() -> Float? {
            guard let v = u32() else { return nil }
            return Float(bitPattern: v)
        }

        guard let boneCountRaw = u16() else { return nil }
        let boneCount = Int(boneCountRaw)
        var boneNames: [String] = []
        boneNames.reserveCapacity(boneCount)
        for _ in 0 ..< boneCount {
            guard let len = u8(), need(Int(len)) else { return nil }
            boneNames.append(String(decoding: data[o ..< o + Int(len)], as: UTF8.self))
            o += Int(len)
        }

        guard let vc = u32(), let tc = u32(), let iw = u8() else { return nil }
        let vertexCount = Int(vc)
        let triCount = Int(tc)
        let indexWidth = Int(iw)
        guard vertexCount > 0, triCount > 0, indexWidth == 2 || indexWidth == 4 else { return nil }

        // 顶点属性：pos(3f) + normal(3f) + uv(2f) + joints(4×u16) + weights(4f)
        let floatCount = vertexCount * (3 + 3 + 2 + 4)
        guard need(floatCount * 4 + vertexCount * 8 + triCount * 3 * indexWidth) else { return nil }

        var positions = [SCNVector3]()
        positions.reserveCapacity(vertexCount)
        for _ in 0 ..< vertexCount {
            guard let x = f32(), let y = f32(), let z = f32() else { return nil }
            positions.append(SCNVector3(x, y, z))
        }

        var normals = [SCNVector3]()
        normals.reserveCapacity(vertexCount)
        for _ in 0 ..< vertexCount {
            guard let x = f32(), let y = f32(), let z = f32() else { return nil }
            normals.append(SCNVector3(x, y, z))
        }

        var uvs = [CGPoint]()
        uvs.reserveCapacity(vertexCount)
        for _ in 0 ..< vertexCount {
            guard let u = f32(), let v = f32() else { return nil }
            // OBJ 的 vt 与 SceneKit 的 textureCoordinates 都是左下原点，不用翻 v
            // gogh 的 OBJ 里 `vt` 的 v 是「图片行」方向（0 在顶部），而 SceneKit 的纹理
            // 坐标 0 在底部，所以这里必须翻一次。不翻的话，贴图里的下摆滚边会跑到衣服
            // 中间：牛仔裤小腿上出现灰蓝色补丁、连衣裙腰上多一道黄条。
            uvs.append(CGPoint(x: CGFloat(u), y: CGFloat(1 - v)))
        }

        // 同 VRoidParts：`.boneIndices` 必须是 UInt16，否则多骨蒙皮会被 SceneKit 丢掉。
        var joints = [UInt16](repeating: 0, count: vertexCount * 4)
        for i in 0 ..< vertexCount * 4 {
            guard let j = u16() else { return nil }
            joints[i] = j
        }

        var weights = [Float](repeating: 0, count: vertexCount * 4)
        for i in 0 ..< vertexCount * 4 {
            guard let w = f32() else { return nil }
            weights[i] = w
        }

        var indices = [UInt32]()
        indices.reserveCapacity(triCount * 3)
        if indexWidth == 2 {
            for _ in 0 ..< triCount * 3 {
                guard let i = u16() else { return nil }
                indices.append(UInt32(i))
            }
        } else {
            for _ in 0 ..< triCount * 3 {
                guard let i = u32() else { return nil }
                indices.append(i)
            }
        }

        let wData = weights.withUnsafeBufferPointer { Data(buffer: $0) }
        let iData = joints.withUnsafeBufferPointer { Data(buffer: $0) }

        let weightSource = SCNGeometrySource(
            data: wData, semantic: .boneWeights, vectorCount: vertexCount,
            usesFloatComponents: true, componentsPerVector: 4,
            bytesPerComponent: 4, dataOffset: 0, dataStride: 16
        )
        let indexSource = SCNGeometrySource(
            data: iData, semantic: .boneIndices, vectorCount: vertexCount,
            usesFloatComponents: false, componentsPerVector: 4,
            bytesPerComponent: 2, dataOffset: 0, dataStride: 8
        )

        let ys = positions.map { CGFloat($0.y) }
        let loY = ys.min() ?? 0
        var sectorMax = [CGFloat](repeating: 0, count: 16)
        for p in positions where CGFloat(p.y) <= loY + 0.05 {
            let r = (p.x * p.x + p.z * p.z).squareRoot()
            guard r > 0.0001 else { continue }
            let a = atan2(Double(p.z), Double(p.x))
            let slot = Int(((a + Double.pi) / (2 * Double.pi)) * 16) % 16
            sectorMax[slot] = max(sectorMax[slot], r)
        }
        let hemR = sectorMax.filter { $0 > 0 }.min() ?? 0
        let hiY = ys.max() ?? 0
        return VRoidParts.Mesh(
            id: id,
            boneNames: boneNames,
            vertexCount: vertexCount,
            triangleCount: triCount,
            minY: loY,
            maxY: hiY,
            hemRadius: hemR,
            torsoHemY: loY,
            profile: VRoidParts.buildProfile(positions, minY: loY, maxY: hiY),
            // gogh 零件的 `.gpart` 里没有 MToon 参数（那批是从服装图集导的，
            // 没有走 VRoid 的材质系统），走布料默认档。描边也一样用默认宽度 ——
            // 它们是画过贴图的衣服，本来就不靠描边立体积。
            mtoon: .cloth,
            positionSource: SCNGeometrySource(vertices: positions),
            normalSource: SCNGeometrySource(normals: normals),
            uvSource: SCNGeometrySource(textureCoordinates: uvs),
            weightSource: weightSource,
            indexSource: indexSource,
            element: SCNGeometryElement(indices: indices, primitiveType: .triangles)
        )
    }
}
