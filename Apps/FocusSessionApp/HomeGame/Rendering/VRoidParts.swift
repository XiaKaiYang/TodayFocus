import AppKit
import Foundation
import SceneKit
import simd

// MARK: - VRoid 换装零件
//
// 换装网格来自 VRoid Studio 导出的 `N00_*` 部件（上装 / 下装 / 鞋 / 袜 / 配饰），
// 由 `tmp/vroid_probe/export_parts.py` 转成紧凑二进制、再用
// `tmp/vroid_probe/emit_app_assets.py` 打包成 `AvatarParts.bin`。
//
// 两个关键事实决定了这里的实现：
//
// 1. **骨架同源**。零件引用的 `J_Adj_*` / `J_Sec_*` 与 VRM 的 `J_Bip_*` 是同一套
//    VRoid 骨架，只是 VRoid 只在有服装用到调整骨时才导出 `J_Adj_*`。所以骨名可以
//    用几条确定性规则换算过去（见 `mapBone`），不需要猜也不需要重定向表。
//
// 2. **逆绑定矩阵必须用 VRM 自己的**。零件包里虽然也存了一份，但它是行主序而
//    SceneKit 用列主序（互为转置），且稀疏矩阵解码有偏差；VRM 的
//    `SCNSkinner.boneInverseBindTransforms` 是权威值，直接拿它绑，位置就天然对齐。
//
// 代价是把 `J_Adj_*` 的中间骨塌缩到了对应的 `J_Bip_*`：裙摆没有布料摆动，
// 极端姿势下身体可能穿出衣服。这是已知取舍，换来的是零重定向成本。

enum VRoidParts {

    /// 一件衣服的「内壁剖面」：按高度分层、按方位分格，记录每处布料的外沿半径。
    ///
    /// 为什么必须二维：衣服横截面是椭的。西装下摆在腰部左右 0.163、前后只有 0.07~0.11，
    /// 而百褶裙是圆的 0.12~0.17。用一个半径去收下装 —— 按前后能塞进去的尺寸收，
    /// 左右就白白窄掉 5cm，裙子被压得比腰还细，直接陷进身体里，从侧面看像断成两截；
    /// 按左右收，前后又照样戳出来。逐方位逐高度夹，裙子才会变成跟衣腔一样的椭圆。
    struct Profile: Sendable {
        /// 第 0 层的 y
        let baseY: CGFloat
        /// 层高
        let step: CGFloat
        let layers: Int
        let sectors: Int
        /// 行主序：层 × 方位。0 表示该格没有布料
        var radii: [CGFloat]

        func sectorIndex(_ azimuth: Double) -> Int {
            let a = (azimuth + Double.pi) / (2 * Double.pi)
            var s = Int(a * Double(sectors))
            s = ((s % sectors) + sectors) % sectors
            return s
        }

        /// 某个高度区间内所有方位的最大半径。
        ///
        /// 给「手臂要放多开」用：手垂在胯侧时会扫过一段高度，只要这一段里最宽的
        /// 那一格都比手远，手就不会插进裙子。区间外的层不参与。
        func maxRadius(from lo: CGFloat, to hi: CGFloat) -> CGFloat {
            guard layers > 0, sectors > 0 else { return 0 }
            // 下界向上取、上界向下取：区间外的层一律不算。取整方向错了会把下摆
            // 最低那一圈（褶尖最宽处）也捞进来，手臂就得多张 4°。
            let l0 = min(max(Int(((lo - baseY) / step).rounded(.up)), 0), layers - 1)
            var l1 = min(max(Int(((hi - baseY) / step).rounded(.down)), 0), layers - 1)
            // 区间比一层还窄时两个取整会打架（l0 进到下一层、l1 还留在上一层），
            // 空区间会让整段查询静默返回 0 —— 曾经因此让叠穿的撑开量全部失效。
            if l1 < l0 { l1 = l0 }
            guard l1 >= l0 else { return 0 }
            var best: CGFloat = 0
            for l in l0 ... l1 {
                for s in 0 ..< sectors {
                    let r = radii[l * sectors + s]
                    if r > best { best = r }
                }
            }
            return best
        }

        /// 查 (y, 方位) 处的布料半径。相邻层之间线性插值，查不到返回 nil。
        func radius(y: CGFloat, azimuth: Double) -> CGFloat? {
            guard layers > 0, sectors > 0 else { return nil }
            let f = (y - baseY) / step
            let l0 = min(max(Int(f.rounded(.down)), 0), layers - 1)
            let l1 = min(l0 + 1, layers - 1)
            let fy = min(max(f - CGFloat(l0), 0), 1)
            let s = sectorIndex(azimuth)
            let a = radii[l0 * sectors + s]
            let b = radii[l1 * sectors + s]
            if a <= 0 { return b > 0 ? b : nil }
            if b <= 0 { return a }
            return a + (b - a) * fy
        }
    }

    /// 位置哈希：0.1mm 网格。用来找「同一处的多份顶点」（布料接缝）
    private static func weldKey(_ p: SCNVector3) -> Int64 {
        let q: CGFloat = 10000
        let ix = Int64((CGFloat(p.x) * q).rounded())
        let iy = Int64((CGFloat(p.y) * q).rounded())
        let iz = Int64((CGFloat(p.z) * q).rounded())
        return (ix &* 73856093) ^ (iy &* 19349663) ^ (iz &* 83492791)
    }

    /// 把一个顶点沿径向推到素体轮廓外面至少 `margin`。
    ///
    /// 只改 x/z、不动 y —— 竖直位置是版型的一部分（腰线、裙长），动了就变形了。
    private static func clearOfBody(_ p: SCNVector3, body: Profile, margin: CGFloat) -> SCNVector3 {
        let r = (p.x * p.x + p.z * p.z).squareRoot()
        guard r > 0.0001 else { return p }
        let azimuth = atan2(Double(p.z), Double(p.x))
        guard let br = body.radius(y: CGFloat(p.y), azimuth: azimuth) else { return p }
        let need = br + margin
        guard need > r else { return p }
        let k = need / r
        return SCNVector3(p.x * k, p.y, p.z * k)
    }

    /// 把 `positions[start...]` 里相距小于 `radius` 的顶点并到同一个位置（填缝用）。
    ///
    /// 用 3D 网格哈希做近邻查询，只改位置、不改索引和权重 —— 两条相邻布条的边界顶点
    /// 落到同一点，缝就合上了，三角形最多退化成零面积，不影响渲染。
    private static func weld(_ positions: inout [SCNVector3], from start: Int, radius: CGFloat) {
        guard start < positions.count, radius > 0 else { return }
        let cell = Double(radius)
        let r2 = cell * cell
        var grid: [Int64: Int] = [:]

        func key(_ ix: Int, _ iy: Int, _ iz: Int) -> Int64 {
            (Int64(ix) &* 73856093) ^ (Int64(iy) &* 19349663) ^ (Int64(iz) &* 83492791)
        }

        for i in start ..< positions.count {
            let p = positions[i]
            let cx = Int((Double(p.x) / cell).rounded(.down))
            let cy = Int((Double(p.y) / cell).rounded(.down))
            let cz = Int((Double(p.z) / cell).rounded(.down))
            var hit: Int?
            search: for dx in -1 ... 1 {
                for dy in -1 ... 1 {
                    for dz in -1 ... 1 {
                        guard let j = grid[key(cx + dx, cy + dy, cz + dz)] else { continue }
                        let q = positions[j]
                        let ax = Double(q.x - p.x), ay = Double(q.y - p.y), az = Double(q.z - p.z)
                        if ax * ax + ay * ay + az * az <= r2 { hit = j; break search }
                    }
                }
            }
            if let j = hit {
                positions[i] = positions[j]
            } else {
                grid[key(cx, cy, cz)] = i
            }
        }
    }

    /// 从绑姿势顶点建剖面。
    ///
    /// - Parameter maxRadius: 超过这个半径的顶点不算「衣腔」。T-pose 下袖子和下摆外扩
    ///   能到 0.3 以上，把它们算进去，剖面会偏大，下装就收不到位。
    static func buildProfile(
        _ positions: [SCNVector3],
        minY: CGFloat,
        maxY: CGFloat,
        step: CGFloat = 0.02,
        sectors: Int = 16,
        maxRadius: CGFloat = 0.32
    ) -> Profile {
        let span = max(maxY - minY, 0.001)
        let layers = max(1, Int((span / step).rounded(.up)) + 1)
        var radii = [CGFloat](repeating: 0, count: layers * sectors)

        for p in positions {
            let r = (p.x * p.x + p.z * p.z).squareRoot()
            guard r > 0.0001, r <= maxRadius else { continue }
            let l = min(max(Int(((CGFloat(p.y) - minY) / step).rounded(.down)), 0), layers - 1)
            let s = Int(((atan2(Double(p.z), Double(p.x)) + Double.pi) / (2 * Double.pi)) * Double(sectors)) % sectors
            let i = l * sectors + s
            if r > radii[i] { radii[i] = r }
        }

        if ProcessInfo.processInfo.environment["VROID_PROFILEDBG"] == "1" {
            var counts = [Int](repeating: 0, count: layers)
            var far = 0
            for p in positions {
                let r = (p.x * p.x + p.z * p.z).squareRoot()
                guard r > 0.0001 else { continue }
                if r > maxRadius { far += 1; continue }
                let l = min(max(Int(((CGFloat(p.y) - minY) / step).rounded(.down)), 0), layers - 1)
                counts[l] += 1
            }
            print("PROFILEDBG n=\(positions.count) minY=\(minY) maxY=\(maxY) layers=\(layers) far=\(far) counts=\(counts)")
        }

        // 补洞 1：同一层里没布料的方位，用最近的有料方位补。
        // 下摆最低那一圈常常只有两侧/半圈有顶点（下摆是弧线，前中高），
        // 不补的话那些方位查出来是 nil，下装在前后就不收，照样戳出来。
        for l in 0 ..< layers {
            let row = l * sectors
            let filled = (0 ..< sectors).filter { radii[row + $0] > 0 }
            guard !filled.isEmpty else { continue }
            for s in 0 ..< sectors where radii[row + s] <= 0 {
                var best = CGFloat(0)
                var bestDist = Int.max
                for f in filled {
                    let d = min(abs(f - s), sectors - abs(f - s))
                    if d < bestDist { bestDist = d; best = radii[row + f] }
                }
                radii[row + s] = best
            }
        }

        // 补洞 2：整层都没顶点的，用上下最近的有料层线性插值
        let emptyLayers = (0 ..< layers).filter { l in
            (0 ..< sectors).allSatisfy { radii[l * sectors + $0] <= 0 }
        }
        for l in emptyLayers {
            let below = (0 ..< l).reversed().first { bl in
                (0 ..< sectors).contains { radii[bl * sectors + $0] > 0 }
            }
            let above = ((l + 1) ..< layers).first { al in
                (0 ..< sectors).contains { radii[al * sectors + $0] > 0 }
            }
            switch (below, above) {
            case let (b?, a?):
                let t = CGFloat(l - b) / CGFloat(a - b)
                for s in 0 ..< sectors {
                    radii[l * sectors + s] = radii[b * sectors + s] * (1 - t) + radii[a * sectors + s] * t
                }
            case let (b?, nil):
                for s in 0 ..< sectors { radii[l * sectors + s] = radii[b * sectors + s] }
            case let (nil, a?):
                for s in 0 ..< sectors { radii[l * sectors + s] = radii[a * sectors + s] }
            default:
                break
            }
        }

        return Profile(baseY: minY, step: step, layers: layers, sectors: sectors, radii: radii)
    }

    /// 一个零件的网格数据（已解析成可复用几何源）
    final class Mesh: @unchecked Sendable {
        let id: String
        let boneNames: [String]
        let vertexCount: Int
        let triangleCount: Int
        /// 绑姿势下的竖直范围。上装用它当下摆高度（决定下装哪一段要收进去）
        let minY: CGFloat
        let maxY: CGFloat
        /// 下摆处的**内切**半径，绕身体竖轴量。只用于调试/日志，收窄已改走 `profile`。
        let hemRadius: CGFloat
        /// 躯干下摆高度：只看半径 < 0.18 的顶点，袖口不算。
        ///
        /// `minY` 是整件的最低点，长袖衫的袖口往往比衣摆还低，拿它当衣摆会把
        /// 裙腰抬到离谱的高度。这里只量躯干那一圈。
        let torsoHemY: CGFloat
        /// 内壁剖面：上装用它当下装的「可占空间」，见 `Profile`
        let profile: Profile

        /// 这个零件**自己的** MToon 参数，直接从 `.vpart` 头里读出来（逆向产物）。
        ///
        /// 早先这里没有这个字段：解析时那 12 个 float 被 `for _ in 0 ..< 12` 读掉就扔，
        /// 所有零件统一套 `MToonPart.cloth` 的三条硬编码常量。51 件服装的参数确实
        /// 几乎一致，但眼镜（黑底、`_ShadeShift` **+0.14**）和素足（粉调、-0.60）
        /// 是例外，统一套 cloth 就全错了。更要紧的是 `_OutlineColor` —— 描边这条
        /// 渲染路径压根没实现过，见 `MToonShading.outlineMaterial`。
        let mtoon: MToonParams

        /// 手垂在胯侧时扫过的那段高度上，这件下装最宽处的半径。
        ///
        /// 百褶裙的褶尖能到 0.24，而手自然下垂时半径只有 0.18 —— 走路时手一摆，
        /// 整只手就陷进裙子里，手指从裙面钻出来。手臂要张多开由这个数决定：
        /// 穿裙子张到褶尖外，穿裤子基本不用张。
        ///
        /// 区间锚在**胯关节**上而不是裙子自身的包围盒：裙腰能高到 1.10，手却在
        /// 0.82，按包围盒算会量到腰头那一圈，量出来偏窄，白张。区间也只取手腕
        /// 到指尖真正扫过的那十几厘米，不把下摆最低那一圈算进去 —— 算了就得多张 4°。
        func armClearance(hipY: CGFloat) -> CGFloat {
            profile.maxRadius(from: hipY - 0.13, to: hipY + 0.02)
        }
        let positionSource: SCNGeometrySource
        let normalSource: SCNGeometrySource
        let uvSource: SCNGeometrySource
        let weightSource: SCNGeometrySource
        let indexSource: SCNGeometrySource
        let element: SCNGeometryElement

        init(
            id: String,
            boneNames: [String],
            vertexCount: Int,
            triangleCount: Int,
            minY: CGFloat,
            maxY: CGFloat,
            hemRadius: CGFloat,
            torsoHemY: CGFloat,
            profile: Profile,
            mtoon: MToonParams,
            positionSource: SCNGeometrySource,
            normalSource: SCNGeometrySource,
            uvSource: SCNGeometrySource,
            weightSource: SCNGeometrySource,
            indexSource: SCNGeometrySource,
            element: SCNGeometryElement
        ) {
            self.id = id
            self.boneNames = boneNames
            self.vertexCount = vertexCount
            self.triangleCount = triangleCount
            self.minY = minY
            self.maxY = maxY
            self.hemRadius = hemRadius
            self.torsoHemY = torsoHemY
            self.profile = profile
            self.mtoon = mtoon
            self.positionSource = positionSource
            self.normalSource = normalSource
            self.uvSource = uvSource
            self.weightSource = weightSource
            self.indexSource = indexSource
            self.element = element
        }
    }

    /// 目录条目 → 零件的映射（来自 `AvatarParts.bin` 里的 `__map__`）
    struct Item: Sendable {
        let part: String
        let group: String
        let color: NSColor
        let title: String
        /// 二级分类（「短袖上衣」「连衣裙」…）。用来判断一件上衣是不是整件式，
        /// 决定要不要把下装摘掉 —— 及膝以上的连身裙再叠一条裙子只会穿模。
        let subCategory: String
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
                guard base[0] == 0x41, base[1] == 0x56, base[2] == 0x50, base[3] == 0x54 else { return }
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

    /// 开发态 / 单元测试用的源码树路径。
    /// `#filePath` 可能是相对路径（取决于编译时传参），相对路径要先锚到工作目录，
    /// 否则 `Data(contentsOf:)` 解析不到。
    private static let sourceBinaryURL: URL = {
        let path = #filePath
        let fileURL = path.hasPrefix("/")
            ? URL(fileURLWithPath: path)
            : URL(fileURLWithPath: path, relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
        return fileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/AvatarParts.bin")
    }()

    private static let archive: Archive? = {
        if let url = Bundle.main.url(forResource: "AvatarParts", withExtension: "bin"),
           let a = Archive(url: url) {
            return a
        }
        return Archive(url: sourceBinaryURL)
    }()

    /// 资源包状态，供启动日志/诊断用
    static var statusDescription: String {
        guard let a = archive else {
            return "AvatarParts.bin 未找到或解析失败（源码树回退路径：\(sourceBinaryURL.path)）"
        }
        return "AvatarParts.bin 已加载：\(a.entries.count) 条记录，\(a.data.count / 1024) KB"
    }

    // MARK: 映射表

    private struct MapPayload: Decodable {
        struct PartMeta: Decodable {
            let verts: Int
            let tris: Int
            let bones: Int
        }
        struct ItemMeta: Decodable {
            let part: String
            let group: String
            let color: String
            let title: String
            /// 老版本的 `__map__` 没有这个字段，缺省当空串处理
            let subCategory: String?
        }
        let version: Int
        let parts: [String: PartMeta]
        let items: [String: ItemMeta]
    }

    private static let payload: MapPayload? = {
        guard let data = archive?.blob("__map__") else { return nil }
        return try? JSONDecoder().decode(MapPayload.self, from: data)
    }()

    /// 目录条目 ID → 零件
    static let items: [String: Item] = {
        guard let p = payload else { return [:] }
        var out: [String: Item] = [:]
        out.reserveCapacity(p.items.count)
        for (id, meta) in p.items {
            out[id] = Item(
                part: meta.part,
                group: meta.group,
                color: Self.color(hex: meta.color),
                title: meta.title,
                subCategory: meta.subCategory ?? ""
            )
        }
        return out
    }()

    static var partCount: Int { payload?.parts.count ?? 0 }

    // MARK: - 布料花纹

    /// 布料花纹种类。灰度乘性图，用的时候乘上衣物本身的颜色。
    ///
    /// 为什么需要：`transferable/png` 里 51 个 VRoid 零件的 albedo 全是 8×8 的
    /// 1 位占位图（78 字节），`catalog/named` 那批是 UV 网格线框图 —— 这套素材的
    /// VRoid 衣服**本来就没有彩绘**，颜色全靠材质参数。而 Gogh 零件每件都带真
    /// albedo，有格纹、碎花、印花。两者摆在一起，VRoid 那批就是一片死板的纯色。
    ///
    /// 为什么是花纹而不是织纹：角色 1.7m 高、渲染时约 500px，即 ~294px/m。真实
    /// 纱线 0.2–1mm，在这个尺度下是 0.06–0.3 个像素，**根本看不见**。试过做平纹
    /// 织纹（8 根线/图、平铺 12 遍），每根纱占 3px，整件衣服变成规则的菱形网格，
    /// 像纱窗，比纯色更假。这个尺度上能看见的只有 ≥2cm 的结构，而那正好就是
    /// 「一眼认出这是什么布料」的东西：毛衣的罗纹、牛仔的斜纹、衬衫的细条、
    /// 大衣的人字呢。
    enum Fabric: String, CaseIterable {
        case plain      // 汗布（细竖纹）：卫衣、素色 T
        case rib        // 罗纹：针织、毛衣、袜子
        case twill      // 斜纹：牛仔、工装、西裤、帆布帽
        case stripe     // 细条：衬衫、水手服、斜纹领带
        case check      // 小格：裙子、休闲衬衫
        case herring    // 人字呢：西装、大衣
        case floral     // 碎花：连身裙
        case leather    // 皮革：皮鞋、靴子
        case straw      // 草编：草帽
        case fur        // 毛皮：兽耳、尾巴
        case satin      // 缎面/丝绒：礼帽、领结、缎带
    }

    /// 各花纹在 UV 上平铺多少遍。
    ///
    /// 这个值只能靠实测定：这批零件的 UV 没有统一的「1 个 UV 单位 = 多少米」。
    /// 大部分上衣是整件铺满 0..1，但百褶裙是**分片拼的**，每个褶片各自铺满
    /// 0..1 —— 同一套参数在裙子上就是「一片一个花纹」，在衬衫上是「整件几十个」。
    ///
    /// **按最小的那个尺度定，不是按最大的。** 这套图最早是按校验器里 700px 高的
    /// 角色调的（~410px/m），花纹 4–12px，很清楚；但衣柜缩略图里角色只有
    /// 260px 高（~284px/m），房间里的角色更是只有 50–90px（~53px/m）。同一组
    /// 参数在 284px/m 下每一根纱只剩 2px，被 mipmap 一平均就**整片消失**，
    /// 衣服退化成一块平涂 —— 这才是「全是纯色」的真正原因。
    /// 所以整体减半：每一根纱粗一倍，缩略图尺度下仍有 4–6px，看得见。
    static let fabricRepeat: [Fabric: CGFloat] = [
        .plain: 4, .rib: 8, .twill: 3, .stripe: 3,
        .check: 4, .herring: 4, .floral: 4,
        .leather: 4, .straw: 2, .fur: 3, .satin: 3,
    ]

    /// 七张花纹图，一次性从 `AvatarParts.bin` 里读出来（每张 ~40KB）。
    static let fabricTextures: [Fabric: NSImage] = {
        var out: [Fabric: NSImage] = [:]
        for f in Fabric.allCases {
            guard let data = archive?.blob("__fab_\(f.rawValue)__"),
                  let img = NSImage(data: data) else { continue }
            out[f] = img
        }
        if ProcessInfo.processInfo.environment["VROID_FABRICDBG"] == "1" {
            print("FABTEX loaded=\(out.count)/\(Fabric.allCases.count) "
                  + Fabric.allCases.map { out[$0] == nil ? "\($0.rawValue)×" : "\($0.rawValue)✓" }
                        .joined(separator: " "))
        }
        return out
    }()

    /// 按零件名推断该用什么布料。
    ///
    /// 用 itemID 的英文名判断，**不用** `title`/`subCategory` —— 这套素材的中文
    /// 元数据是错位的（`top_casual_hoodie` 写着「高领长袖连身裙」，
    /// `bottom_pleated_mini` 写着「直筒长裤」），照它分只会张冠李戴。
    static func fabric(forPart part: String) -> Fabric {
        guard let entry = items.first(where: { $0.value.part == part }) else { return .plain }
        let id = entry.key
        if let forced = ProcessInfo.processInfo.environment["VROID_FABRIC"] {
            if forced == "off" { return .plain }
            if let f = Fabric(rawValue: forced) { return f }
        }
        let s = id.lowercased()

        // ---- 配饰 / 鞋 / 袜：先按分组走，再按名字细分 ----
        // 按分组是有原因的：只按名字匹配时 `_tail` 会撞上 `bottom_tailored_pants`
        // （"tailored" 里含 "_tail"），西裤被当成毛皮；`tie` 会抢先吃掉
        // `acc_tie_sailor_scarf`，领巾变成缎面。
        switch entry.value.group {
        case "socks":
            return .rib
        case "shoes":
            // 帆布鞋和运动鞋是织物鞋面，其余是皮。
            if s.contains("canvas") || s.contains("sneaker") || s.contains("runner") {
                return .twill
            }
            return .leather
        case "accessory":
            if s.contains("straw_hat") { return .straw }
            if s.contains("silk_hat") || s.contains("witch_hat") { return .satin }
            if s.contains("_cap") { return .twill }          // 棒球帽/工装帽是帆布
            if s.contains("_ear") || s.contains("_tail") { return .fur }
            if s.contains("scarf") { return .rib }           // 领巾是针织的
            if s.contains("striped") { return .stripe }      // 斜纹领带
            if s.contains("tie") || s.contains("ribbon") { return .satin }
            return .plain                                    // 眼镜：镜片本来就透明
        default:
            break
        }

        // ---- 上衣 / 下装 ----
        if s.contains("knit") || s.contains("cardigan") || s.contains("sweater")
            || s.contains("vest") { return .rib }
        if s.contains("denim") || s.contains("jeans") || s.contains("cargo")
            || s.contains("tailored") { return .twill }
        // 西装用粗花呢；拉链外套是抓绒，别跟着蹭人字呢 —— 它在细密处会糊成一片斑。
        if s.contains("blazer") { return .herring }
        if s.contains("sailor") { return .stripe }
        if s.contains("dress") || s.contains("onepiece") { return .floral }
        if s.contains("pleated") || s.contains("skirt") { return .check }
        return .plain
    }

    /// 「戴在头上」的配饰：帽子、兽耳。
    ///
    /// 这批配饰是按**光头**做的，尺寸和 VRM 的头发几乎一样（棒球帽 x±0.125、
    /// 顶 1.704；头发 x±0.125、顶 1.719），戴上就整个埋进头发里，看起来像没戴。
    /// 所以要按 `headwearFit` 放大一圈，见 `decode` 里的处理。
    static func isHeadwear(part: String) -> Bool {
        guard let id = items.first(where: { $0.value.part == part })?.key else { return false }
        let s = id.lowercased()
        return s.contains("_cap") || s.contains("hat") || s.contains("_ear")
    }

    /// 帽子/兽耳相对头发放大多少。1.12 是实测出来的：再小帽檐还藏在头发里，
    /// 再大就成了「顶着一个桶」。
    static let headwearFit: CGFloat = 1.12

    /// 头发顶面的世界高度。由 `VRMAvatarRig.measureHairTop()` 量好写进来。
    /// 帽子底边落在它上面一点，头发就从帽子下面露出来 —— 跟真人戴帽子一样。
    nonisolated(unsafe) static var hairTopY: CGFloat?

    /// 环境变量读一个小数，读不到就用默认值。调参时省一次重新编译。
    static func tune(_ key: String, _ fallback: CGFloat) -> CGFloat {
        guard let s = ProcessInfo.processInfo.environment[key], let v = Double(s) else {
            return fallback
        }
        return CGFloat(v)
    }

    /// 把花纹按给定颜色染好：花纹当明度，颜色当色相。
    ///
    /// 试过 `SCNMaterial.multiply`，不行 —— 那是 SceneKit 的**混合**属性（和
    /// `screen`/`subtract` 一类），只在不透明几何体与背后像素做合成时起作用，
    /// 对 `blendMode = .replace` 的实体表面等于没写。结果就是花纹（接近白）直接
    /// 当成了最终颜色，所有衣服都变成白衬衫。
    ///
    /// 所以只能把颜色乘进像素里。256×256 的图，一次几毫秒，每次换装重新生成
    /// 也感觉不到。
    static func fabricTexture(tint: NSColor, fabric: Fabric) -> NSImage? {
        guard let pat = fabricTextures[fabric],
              let tiff = pat.tiffRepresentation,
              let src = NSBitmapImageRep(data: tiff)
        else { return nil }
        let w = src.pixelsWide, h = src.pixelsHigh
        guard let dst = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: dst)
        else { return nil }

        let rect = NSRect(x: 0, y: 0, width: w, height: h)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        src.draw(in: rect)
        // 颜色以 multiply 盖上去：花纹亮处保持原色，暗处按颜色压下去。
        tint.set()
        rect.fill(using: .multiply)
        NSGraphicsContext.restoreGraphicsState()

        let out = NSImage(size: NSSize(width: w, height: h))
        out.addRepresentation(dst)
        return out
    }

    static func item(forID id: String) -> Item? {
        items[id]
    }

    /// 按零件名反查分组（top / bottom / shoes …）。给验证工具用：
    /// 节点名里存的是 `part`，而查表键是 itemID，两者不是一回事。
    static func group(ofPart part: String) -> String? {
        items.first { $0.value.part == part }?.value.group
    }

    /// 这件上衣是不是「整件式」（连身裙 / 连体衣），穿它就不该再叠下装。
    ///
    /// 早先只认零件名里带 `OnePiece` 的，结果那三件及踝长连衣裙（`N00_007_0x_Tops`）
    /// 没被识别，再叠一条裙子就是两层布互相穿模。现在按二级分类判断，
    /// 也顺手覆盖了及膝的连身裙。
    static func isOnePiece(topID: String) -> Bool {
        guard let item = items[topID] else { return false }
        if item.part.contains("OnePiece") { return true }
        return ["连身裙", "连衣裙", "连体衣"].contains(item.subCategory)
    }

    private static func color(hex: String) -> NSColor {
        let s = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        guard s.count == 6 else { return NSColor(white: 0.6, alpha: 1) }
        return NSColor(
            srgbRed: CGFloat((v >> 16) & 0xFF) / 255,
            green: CGFloat((v >> 8) & 0xFF) / 255,
            blue: CGFloat(v & 0xFF) / 255,
            alpha: 1
        )
    }

    // MARK: 网格解码

    private final class MeshCache: @unchecked Sendable {
        private let cache: NSCache<NSString, Mesh> = {
            let c = NSCache<NSString, Mesh>()
            c.countLimit = 96
            return c
        }()

        func mesh(for id: String) -> Mesh? {
            cache.object(forKey: id as NSString)
        }

        func store(_ m: Mesh) {
            cache.setObject(m, forKey: m.id as NSString)
        }

        func removeAll() {
            cache.removeAllObjects()
        }
    }

    private static let cache = MeshCache()

    /// 素体轮廓。由 `VRMAvatarRig` 在初始化时从 VRM 的 Body 网格量好写进来。
    ///
    /// 为什么需要：这批零件是按 **F00/M00** 体型做的，而 `UserAvatar.vrm` 是 **N00**。
    /// 两者腰围差将近 1cm —— 百褶裙的腰头（前后 0.079）比 N00 的腰（0.09）还细，
    /// 穿上就直接陷进身体里，从侧面看裙腰上有一块皮肤色的三角。
    /// 有了它，所有零件都能被推到「身体外 3mm」，不再有这类问题。
    ///
    /// `nonisolated(unsafe)`：只在装配角色时（主线程、建网格之前）写一次，
    /// 之后所有读都发生在同一个线程上，不需要再加锁。
    nonisolated(unsafe) static var bodyProfile: Profile?

    /// 换过素体就清一次，否则缓存里的网格还是按旧轮廓做的
    static func invalidateCache() {
        cache.removeAll()
    }

    /// 取（并缓存）某个零件的网格。首次调用会解析二进制并建几何源。
    ///
    /// - Parameter waistUpTo: 只对下装有意义。把裙腰/裤腰的顶边拉到这个高度，
    ///   用来塞进短上衣下面 —— 否则上衣下摆和裙腰之间会留一圈皮肤（见
    ///   `VRMAvatarRig.applyAppearance` 里的两段式叠穿）。
    /// - Parameter headFit: 只对帽子/耳朵有意义。见 `decode` 里的说明。
    static func mesh(forPart part: String, lined: Bool = false, waistUpTo: CGFloat? = nil,
                     shell: CGFloat? = nil, headFit: CGFloat? = nil,
                     headBase: CGFloat? = nil) -> Mesh? {
        var key = lined ? "\(part)#lined" : part
        if let t = waistUpTo { key += "#waist\(Int((t * 1000).rounded()))" }
        if let s = shell { key += "#sh\(Int((s * 1000).rounded()))" }
        if let f = headFit { key += "#hat\(Int((f * 100).rounded()))" }
        if let b = headBase { key += "#hb\(Int((b * 1000).rounded()))" }
        if let hit = cache.mesh(for: key) { return hit }
        guard let data = archive?.blob(part) else { return nil }
        guard let built = decode(data, id: key, waistUpTo: waistUpTo, lined: lined,
                                 shell: shell, headFit: headFit, headBase: headBase) else { return nil }
        cache.store(built)
        return built
    }

    // MARK: - 贴身配饰的重新贴合

    /// 贴在身体上、位置按某件衣服烘死的配饰。
    ///
    /// 目前只有腰部蝴蝶结。它的顶点是在 `Tools/avatar-assets/build_waist_bow.py`
    /// 里按深蓝洋装（`N00_002_03_Tops`）的腰围算好、烘进 `.vpart` 的。换一件更厚
    /// 的上衣，整件陷进布料里只剩飘带露出来；换一条裤子，飘带又悬在腿外面。
    static let bodyFittedParts: Set<String> = ["Accessory_WaistBow"]

    /// 这些配饰「系在哪个高度」—— 贴合量按这个高度上的布料厚度算。
    ///
    /// 不能拿整件配饰的顶点分布去算：蝴蝶结的飘带垂到大腿，那里早没有上衣了，
    /// 把飘带的位移一起中位进来会把结果带偏 8mm（实测 26.1mm vs 腰上真实的 18mm）。
    /// 系结点在哪，是这件配饰自己的版型决定的，只能写死。
    private static let bodyFittedAnchors: [String: CGFloat] = ["Accessory_WaistBow": 1.105]

    /// 算贴合量时，围绕锚点取多宽的一条带
    private static let fitAnchorBand: CGFloat = 0.015

    /// 烘焙这些配饰时参照的那件衣服。位移量 Δ 是相对它算的。
    private static let fitReferencePart = "N00_002_03_Tops"

    /// 把一件贴身配饰重新贴到**当前**穿着的衣服上。
    ///
    /// 做法：在**系结点**那个高度上，比较两份剖面（烘焙时的参考 / 当前实际穿的），
    /// 得到「这件衣服比当初厚多少」，整件刚性推出去。
    ///
    /// 为什么是**平移**而不是按比例缩放：缩放会把结和白花一起放大（腰粗 30%
    /// 就得到一个 30% 更大的蝴蝶结），那是变形不是贴合。平移量对所有顶点相同，
    /// 所以结、花、飘带的相对尺寸一个像素都不变。
    ///
    /// 为什么是整件平移，而不是逐顶点各推各的（v1 的写法）：实测换成长袖宽松上衣
    /// 时，逐顶点位移在飘带 25cm 的长度上从 -37mm 一路变到 +60mm —— 飘带被拉成
    /// 波浪，像揉皱的锡纸，比不贴还难看。衣服的「厚度」是一个数，配饰就该整体挪
    /// 一个数。
    ///
    /// 只往外推、不往里推（Δ ≥ 0）：烘焙位置本来就是贴着洋装量的，再往里推只会
    /// 陷进身体。换一件**更薄**的上衣，它宁可松一点，也不该埋进去。
    ///
    /// 上限 +35mm：再大就不是「衣服厚」而是量错了（比如剖面在那一层没有布料，
    /// `radius` 静默返回了最底那一层）。
    ///
    /// 参考剖面取不到时原样返回：宁可不动，也别拿错的参考把它推到奇怪的位置。
    static func refit(_ mesh: Mesh, onto current: Profile?) -> Mesh {
        guard let current,
              let ref = Self.mesh(forPart: Self.fitReferencePart)?.profile
        else { return mesh }

        let src = mesh.positionSource
        let n = src.vectorCount
        let stride = src.dataStride
        let offset = src.dataOffset
        guard n > 0, stride >= 12 else { return mesh }

        var pts = [SCNVector3](repeating: SCNVector3Zero, count: n)
        src.data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            for i in 0 ..< n {
                let f = base.advanced(by: offset + i * stride)
                    .assumingMemoryBound(to: Float.self)
                pts[i] = SCNVector3(CGFloat(f[0]), CGFloat(f[1]), CGFloat(f[2]))
            }
        }

        // 系结点的高度：这件配饰自己登记过就用登记的，没登记就退回几何中位高度
        let anchorY = Self.bodyFittedAnchors[mesh.id]
            ?? pts.map(\.y).sorted()[n / 2]

        var deltas: [CGFloat] = []
        for i in 0 ..< n {
            let p = pts[i]
            guard abs(p.y - anchorY) <= Self.fitAnchorBand else { continue }
            let r = (p.x * p.x + p.z * p.z).squareRoot()
            // 轴线上的顶点没有方位可言，推它只会把它拽到随机方向
            guard r > 1e-4 else { continue }
            let az = Double(atan2(Float(p.z), Float(p.x)))
            guard let rc = current.radius(y: p.y, azimuth: az),
                  let rr = ref.radius(y: p.y, azimuth: az),
                  rr > 1e-4
            else { continue }
            deltas.append(rc - rr)
        }
        guard !deltas.isEmpty else { return mesh }

        deltas.sort()
        let raw = deltas[deltas.count / 2]
        // 只往外推；上限 35mm 防越界值
        let d = min(max(raw, 0), 0.035)
        guard d > 0.0005 else { return mesh }

        var moved = 0
        for i in 0 ..< n {
            let p = pts[i]
            let r = (p.x * p.x + p.z * p.z).squareRoot()
            guard r > 1e-4 else { continue }
            pts[i] = SCNVector3(p.x + p.x / r * d, p.y, p.z + p.z / r * d)
            moved += 1
        }
        guard moved > 0 else { return mesh }

        // 调试钩子用**文件**不用环境变量：`open -a` 不把 shell 的 env 传给 GUI
        // 进程，`launchctl setenv` 又要 root。`touch /tmp/wb_fitdbg` 即开。
        if ProcessInfo.processInfo.environment["VROID_FITDBG"] == "1"
            || FileManager.default.fileExists(atPath: "/tmp/wb_fitdbg") {
            let msg = String(
                format: "REFIT %@ 锚点y=%.3f 平移%+.1fmm（原始中位%+.1f）%d/%d 顶点\n",
                mesh.id, anchorY, d * 1000, raw * 1000, moved, n)
            print(msg, terminator: "")
            let url = URL(fileURLWithPath: "/tmp/wb_fit.log")
            if let h = try? FileHandle(forWritingTo: url) {
                h.seekToEndOfFile()
                h.write(Data(msg.utf8))
                try? h.close()
            } else {
                try? Data(msg.utf8).write(to: url)
            }
        }

        // 只改 x/z，y 范围不变；其余字段原样带过去
        return Mesh(
            id: mesh.id + "#fit",
            boneNames: mesh.boneNames,
            vertexCount: mesh.vertexCount,
            triangleCount: mesh.triangleCount,
            minY: mesh.minY,
            maxY: mesh.maxY,
            hemRadius: mesh.hemRadius,
            torsoHemY: mesh.torsoHemY,
            profile: mesh.profile,
            mtoon: mesh.mtoon,
            positionSource: SCNGeometrySource(vertices: pts),
            normalSource: mesh.normalSource,
            uvSource: mesh.uvSource,
            weightSource: mesh.weightSource,
            indexSource: mesh.indexSource,
            element: mesh.element
        )
    }

    /// 取一个「把下装罩在里面」的上装网格。
    ///
    /// 叠穿时该让谁变形，这个问题试过两条路才定下来：
    ///
    /// - **收下装**（先前的做法）：上衣内腔在腰部前后只有 0.105，比腰本身还窄。
    ///   裙子要收进去就得收到 0.09 以下，结果整条裙子被压进身体里 —— 正面看裙子
    ///   断成两截，侧面看能直接看见大腿从布缝里透出来。
    /// - **撑上装**（现在）：裙子一个顶点都不动，把上衣在裙子占据的高度区间撑到
    ///   裙子外沿以外。这也更像真实穿着：百褶裙穿在衬衫里面，是衬衫被撑起来。
    ///
    /// - Parameters:
    ///   - under: 下装网格。用它的剖面（`Profile`）逐高度逐方位查外沿。
    ///   - gap: 两层布之间留多少。上衣挂脊椎、下装挂胯，走路时躯干有反向转体，
    ///     半径 0.17 处两层布的相对位移能到 13mm；裙褶尖还会沿切向甩出去。
    ///     30mm 对西装下摆够用，但对「针织背心 + 百褶长裙」这种组合不够 ——
    ///     背心是贴着躯干收腰的，静止姿势下裙胯就从背心正面戳出四大块。
    ///     逐档实测（26 套 × 4 相位，见 `scan_mg.py`）：30mm 1544px、45mm 500px、
    ///     55mm 338px 且大块穿透全部消失，取 55mm。
    static func mesh(
        forPart part: String,
        covering under: Mesh,
        gap: CGFloat = 0.055,
        shell: CGFloat? = nil
    ) -> Mesh? {
        let gap = CGFloat(Double(ProcessInfo.processInfo.environment["VROID_GAP"] ?? "") ?? Double(gap))
        let key = "\(part)#cover\(under.id)-\(Int((gap * 1000).rounded()))"
            + (shell.map { "#sh\(Int(($0 * 1000).rounded()))" } ?? "")
        if let hit = cache.mesh(for: key) { return hit }
        guard let data = archive?.blob(part) else { return nil }
        guard let built = decode(data, id: key,
                                 coverProfile: under.profile,
                                 coverRange: (under.minY, under.maxY),
                                 gap: gap,
                                 shell: shell) else { return nil }
        if ProcessInfo.processInfo.environment["VROID_TUCKDBG"] == "1" {
            print(String(format: "COVER %@ over %@ range[%.3f,%.3f] gap=%.3f",
                         part, under.id, under.minY, under.maxY, gap))
        }
        if ProcessInfo.processInfo.environment["VROID_COVERDBG"] == "1" {
            let up = under.profile, tp = built.profile
            // 逐方位对比：只看「最大值」会掩盖单个方位上的缺口，而穿模正是从
            // 某一两个方位的局部缺口戳出来的。
            for frac in [0.55, 0.70, 0.85, 1.0] as [CGFloat] {
                let y = under.minY + (under.maxY - under.minY) * frac
                let lu = Int(((y - up.baseY) / up.step).rounded())
                let lt = Int(((y - tp.baseY) / tp.step).rounded())
                guard lu >= 0, lu < up.layers, lt >= 0, lt < tp.layers else { continue }
                var du: [String] = [], dt: [String] = []
                var worst: CGFloat = 0
                for s in 0 ..< min(up.sectors, tp.sectors) {
                    let a = up.radii[lu * up.sectors + s]
                    let b = tp.radii[lt * tp.sectors + s]
                    du.append(String(format: "%.2f", a))
                    dt.append(String(format: "%.2f", b))
                    if a + gap - b > worst { worst = a + gap - b }
                }
                print("  COVERDBG y=\(String(format: "%.3f", y)) 缺口=\(String(format: "%.3f", worst))")
                print("    under=\(du.joined(separator: ","))")
                print("    top  =\(dt.joined(separator: ","))")
            }
        }
        cache.store(built)
        return built
    }

    private     static func decode(
        _ data: Data,
        id: String,
        coverProfile: Profile? = nil,
        coverRange: (CGFloat, CGFloat)? = nil,
        gap: CGFloat = 0.016,
        waistUpTo: CGFloat? = nil,
        lined: Bool = false,
        shell: CGFloat? = nil,
        headFit: CGFloat? = nil,
        headBase: CGFloat? = nil
    ) -> Mesh? {
        var o = 0
        let n = data.count

        func need(_ k: Int) -> Bool { o + k <= n }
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
        func str() -> String? {
            guard let len = u32() else { return nil }
            let k = Int(len)
            guard need(k) else { return nil }
            let s = String(decoding: data[o ..< o + k], as: UTF8.self)
            o += k
            return s
        }

        guard n > 8, String(decoding: data[0 ..< 8], as: UTF8.self) == "VPART001" else { return nil }
        o = 8

        guard let vc = u32(), let ic = u32(), let bc = u32() else { return nil }
        let vertexCount = Int(vc)
        let indexCount = Int(ic)
        let boneCount = Int(bc)
        guard vertexCount > 0, indexCount > 0 else { return nil }

        // 零件名 / 材质名。材质名形如 `N00_007_01_Tops_01_CLOTH`，和
        // `Tools/avatar-assets/cloth_mtoon_params.json` 的键对得上，留着备查。
        guard let partID = str(), str() != nil else { return nil }

        // 逆向产物：零件头里自带 `_Color` / `_ShadeColor` / `_OutlineColor` 三组 rgba
        // （12 个 float），加 `_ShadeShift` / `_CutoutCutoff`。
        //
        // 早先这里是 `for _ in 0 ..< 12 { guard f32() != nil else { return nil } }` ——
        // 读出来直接扔掉，于是所有零件套同一份 `MToonPart.cloth` 硬编码。查过 51 件
        // 的实际值之后确认：服装那批确实几乎一致（都是白 + 蓝调 shade + -0.30），
        // 但**眼镜是黑底、_ShadeShift +0.14**，素足是粉调 -0.60，头发 shade 纯白。
        // 统一套 cloth 等于把这些例外全抹平了。
        guard let cr = f32(), let cg = f32(), let cb = f32(), f32() != nil,   // _Color
              let sr = f32(), let sg = f32(), let sb = f32(), f32() != nil,   // _ShadeColor
              let or = f32(), let og = f32(), let ob = f32(), f32() != nil,   // _OutlineColor
              let shadeShift = f32(), let cutoff = f32()
        else { return nil }

        let mtoon = MToonParams(
            color: SIMD3(cr, cg, cb),
            shadeColor: SIMD3(sr, sg, sb),
            outlineColor: SIMD3(or, og, ob),
            shadeShift: shadeShift,
            cutoutCutoff: cutoff
        )

        if ProcessInfo.processInfo.environment["VROID_MTOONDBG"] == "1" {
            print(String(format: "MTOON %-40@ C=(%.2f,%.2f,%.2f) S=(%.2f,%.2f,%.2f) O=(%.2f,%.2f,%.2f) shift=%+.2f",
                         partID as NSString, cr, cg, cb, sr, sg, sb, or, og, ob, shadeShift))
        }

        var boneNames: [String] = []
        boneNames.reserveCapacity(boneCount)
        for _ in 0 ..< boneCount {
            guard let name = str() else { return nil }
            boneNames.append(name)
            o += 64   // 自带 IBM：不用（见文件头注释），跳过
        }

        // 顶点属性
        guard need(vertexCount * (3 + 3 + 2 + 4) * 4 + vertexCount * 16 + indexCount * 4) else { return nil }

        var positions = [SCNVector3]()
        positions.reserveCapacity(vertexCount)
        for _ in 0 ..< vertexCount {
            guard let x = f32(), let y = f32(), let z = f32() else { return nil }
            positions.append(SCNVector3(x, y, z))
        }

        // 帽子/耳朵：放大一圈 + 抬到头发顶面之上。
        //
        // 这批配饰是按**光头**做的：棒球帽 x±0.125、穹顶只有 0.09 宽，而 VRM 的
        // 头发 x±0.125、顶到 y=1.719 —— 帽子比头发还小，戴上去整个埋在里面，看起来
        // 就是「没戴帽子」。只放大不行：放大到穹顶比头发宽（约 1.4 倍）时，帽子已经
        // 大得像个桶。真正的戴法是**压在发型上**：先放大一点，再把底边抬到头发顶面，
        // 头发从帽子下面露出来，跟真人戴棒球帽一样。
        if let fit = headFit, fit > 1 {
            var loY = CGFloat.greatestFiniteMagnitude
            var hiY = -CGFloat.greatestFiniteMagnitude
            var cx: CGFloat = 0, cz: CGFloat = 0
            for p in positions {
                loY = min(loY, CGFloat(p.y))
                hiY = max(hiY, CGFloat(p.y))
                cx += CGFloat(p.x)
                cz += CGFloat(p.z)
            }
            cx /= CGFloat(vertexCount)
            cz /= CGFloat(vertexCount)
            let base = headBase ?? loY
            for i in 0 ..< vertexCount {
                positions[i] = SCNVector3(
                    cx + (CGFloat(positions[i].x) - cx) * fit,
                    base + (CGFloat(positions[i].y) - loY) * fit,
                    cz + (CGFloat(positions[i].z) - cz) * fit)
            }
            if ProcessInfo.processInfo.environment["VROID_HATDBG"] == "1" {
                print(String(format: "HATFIT %@ x%.2f  y[%.3f,%.3f] -> [%.3f,%.3f]",
                             id, fit, loY, hiY, base, base + (hiY - loY) * fit))
            }
        }

        var normals = [SCNVector3]()
        normals.reserveCapacity(vertexCount)
        for _ in 0 ..< vertexCount {
            guard let x = f32(), let y = f32(), let z = f32() else { return nil }
            normals.append(SCNVector3(x, y, z))
        }

        // 沿法线外扩一点，让衣服"离身体远一点"。
        //
        // 这批零件是按 F00/M00 体型做的，而 UserAvatar.vrm 是 N00 体型，两者轮廓差
        // 一两毫米。紧身款（连体衣、铅笔裙）正好卡在这个量级上，身体会从布料里穿出来，
        // 表现为腿上/胯上出现一条条皮肤色的裂缝。
        //
        // **外扩前必须焊法线**：布料的接缝处（百褶裙前中、袖子内缝）是两份重合顶点，
        // 各自带着不同方向的法线。直接沿法线外扩，两份顶点会分开 —— 接缝被撕成一条
        // 几毫米宽的缝，从外面看就是裙子正中一道露出皮肤的细线。
        // `shell` 参数由调用方按零件类别给：上衣要厚一点（见 `mesh(forPart:shell:)`）。
        let shellAmt: CGFloat = shell
            ?? CGFloat(Double(ProcessInfo.processInfo.environment["VROID_SHELL"] ?? "") ?? 0.006)
        if shellAmt > 0 {
            var accum: [Int64: (x: CGFloat, y: CGFloat, z: CGFloat)] = [:]
            accum.reserveCapacity(vertexCount)
            for i in 0 ..< vertexCount {
                let k = Self.weldKey(positions[i])
                var a = accum[k] ?? (0, 0, 0)
                a.x += CGFloat(normals[i].x)
                a.y += CGFloat(normals[i].y)
                a.z += CGFloat(normals[i].z)
                accum[k] = a
            }
            for i in 0 ..< vertexCount {
                guard let a = accum[Self.weldKey(positions[i])] else { continue }
                let len = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
                guard len > 1e-6 else { continue }
                normals[i] = SCNVector3(Float(a.x / len), Float(a.y / len), Float(a.z / len))
            }
            for i in 0 ..< vertexCount {
                let p = positions[i]
                let n = normals[i]
                positions[i] = SCNVector3(
                    p.x + n.x * shellAmt,
                    p.y + n.y * shellAmt,
                    p.z + n.z * shellAmt
                )
            }
        }

        // 素体下限、内衬这些「补漏」处理只对**分片拼的**下装做（见下面 `stripBuilt`），
        // 位置挪到了读完索引之后 —— 要先数一遍边界边才知道它是不是分片的。

        // 裙腰加高：把顶边那一圈顶点直接提到 `waistUpTo`。
        //
        // 短上衣（针织衫、背心）下摆比裙腰还高，两者之间会露出一圈皮肤。真实穿法里
        // 是裙腰本身在自然腰位置、被上衣压住，所以这里把裙腰拉高到上衣下摆里面去。
        // 只动最上面 3cm 那一圈，下面不动 —— 腰头被拉长，裙身形状不变。
        if let target = waistUpTo {
            var topY = -CGFloat.greatestFiniteMagnitude
            for p in positions { topY = max(topY, CGFloat(p.y)) }
            if target > topY {
                let band = topY - 0.03
                for i in 0 ..< vertexCount where CGFloat(positions[i].y) >= band {
                    positions[i] = SCNVector3(positions[i].x, target, positions[i].z)
                }
            }
        }

        // 把下装罩进来：在下装占据的高度区间内，上衣半径不足的地方沿径向撑开
        // （见 `mesh(forPart:covering:gap:)`）。
        //
        // 只撑 x/z，不动 y。撑开量是「下装外沿 + gap − 当前半径」，本身就在下装
        // 外面的顶点（宽松外套的下摆）不动 —— 所以这不会把衣服整体吹胖，只把
        // 被裙子顶住的那几处顶起来。
        if let prof = coverProfile, let range = coverRange {
            // 过渡带：上下各 4cm 渐变，避免衣摆/腰线上出现一圈硬折
            let ramp: CGFloat = 0.04
            for i in 0 ..< vertexCount {
                let p = positions[i]
                let y = CGFloat(p.y)
                guard y > range.0 - ramp, y < range.1 + ramp else { continue }
                let r = (p.x * p.x + p.z * p.z).squareRoot()
                // 只处理躯干：袖子和下摆外扩能到 0.3 以上，撑它们只会把衣服撑变形
                guard r > 0.0001, r < 0.32 else { continue }
                let azimuth = atan2(Double(p.z), Double(p.x))
                guard let cloth = prof.radius(y: min(max(y, range.0), range.1), azimuth: azimuth) else { continue }
                let need = cloth + gap
                guard need > r else { continue }
                // 区间两端渐变回原尺寸
                var w: CGFloat = 1
                if y < range.0 { w = (y - (range.0 - ramp)) / ramp }
                if y > range.1 { w = ((range.1 + ramp) - y) / ramp }
                w = min(max(w, 0), 1)
                let target = r + (need - r) * w
                let k = target / r
                positions[i] = SCNVector3(p.x * k, p.y, p.z * k)
            }
        }

        var loY = CGFloat.greatestFiniteMagnitude
        var hiY = -CGFloat.greatestFiniteMagnitude
        for p in positions {
            let y = CGFloat(p.y)
            if y < loY { loY = y }
            if y > hiY { hiY = y }
        }

        // 下摆处的内切半径：上装用它当下装能鼓多粗的上限（见 Mesh.hemRadius 注释）
        var sectorMax = [CGFloat](repeating: 0, count: 16)
        let hemBandTop = loY + 0.05
        for p in positions where CGFloat(p.y) <= hemBandTop {
            let r = (p.x * p.x + p.z * p.z).squareRoot()
            guard r > 0.0001 else { continue }
            let a = atan2(Double(p.z), Double(p.x))
            let slot = Int(((a + Double.pi) / (2 * Double.pi)) * 16) % 16
            sectorMax[slot] = max(sectorMax[slot], r)
        }
        let filled = sectorMax.filter { $0 > 0 }
        let hemR = filled.min() ?? 0

        // 躯干下摆：只统计半径 < 0.18 的顶点，把垂在身侧的袖口排除掉
        var torsoHem = loY
        for p in positions {
            let r = (p.x * p.x + p.z * p.z).squareRoot()
            guard r < 0.18 else { continue }
            let y = CGFloat(p.y)
            if y < torsoHem { torsoHem = y }
        }

        // 内壁剖面在**所有几何修改之后**才算（见下面的素体下限）。
        // 早先在这里算，结果上衣按"还没被素体下限顶出去"的裙子撑开，裙子随后
        // 又被顶出 1.6cm，就从衬衫下摆里戳出来一条品红细线。

        var uvs = [CGPoint]()
        uvs.reserveCapacity(vertexCount)
        for _ in 0 ..< vertexCount {
            guard let u = f32(), let v = f32() else { return nil }
            uvs.append(CGPoint(x: CGFloat(u), y: CGFloat(v)))
        }

        if ProcessInfo.processInfo.environment["VROID_UVDBG"] == "1" {
            let us = uvs.map(\.x), vs = uvs.map(\.y)
            print(String(format: "UVDBG %@  u[%.4f,%.4f] v[%.4f,%.4f]",
                         id, us.min() ?? 0, us.max() ?? 0, vs.min() ?? 0, vs.max() ?? 0))
        }

        // 骨索引一律用 UInt16 —— SceneKit 对 `.boneIndices` 只认 16 位（`bytesPerComponent: 2`）。        // 用 UInt32 时 1 根骨还能凑合，一旦 ≥2 根骨 `SCNSkinner` 会被静默丢掉
        // （`skinner.bones` 变空、`node.skinner` 变 nil），零件就死死停在绑定姿势。
        var weights = [Float](repeating: 0, count: vertexCount * 4)
        var boneIdx = [UInt16](repeating: 0, count: vertexCount * 4)
        for v in 0 ..< vertexCount {
            for k in 0 ..< 4 { guard let w = f32() else { return nil }; weights[v * 4 + k] = w }
            for k in 0 ..< 4 { guard let i = u32() else { return nil }; boneIdx[v * 4 + k] = UInt16(truncatingIfNeeded: i) }
        }

        var indices = [UInt32]()
        indices.reserveCapacity(indexCount)
        for _ in 0 ..< indexCount {
            guard let i = u32() else { return nil }
            indices.append(i)
        }

        // 左右手臂的权重串了。
        //
        // 实测 `N00_002_01_Tops`：左前臂骨名下 119 个顶点里有 32 个落在 x<-0.04
        // （右半身），右前臂骨反过来。上臂、锁骨、躯干骨都是干净的，只有前臂这一级错。
        // 绑定姿势是 T-pose，袖子水平摊在两侧，错位的顶点看不出任何异常；一旦把手臂
        // 放下 60°，这 32 个顶点被拽向对侧，整条袖子就在肩根被扯成一片扁平的"翅膀"。
        //
        // 纠正方式：按顶点自己所在的一侧，把「左右臂骨」换成镜像的那一根。权重值不动，
        // 只换索引 —— 权重本身是这份资产里唯一可信的东西。
        var mirror = [Int](repeating: -1, count: boneNames.count)
        for (i, nm) in boneNames.enumerated() {
            let flipped: String?
            if nm.contains("_L_") { flipped = nm.replacingOccurrences(of: "_L_", with: "_R_") }
            else if nm.contains("_R_") { flipped = nm.replacingOccurrences(of: "_R_", with: "_L_") }
            else if nm.hasPrefix("Left") { flipped = "Right" + nm.dropFirst(4) }
            else if nm.hasPrefix("Right") { flipped = "Left" + nm.dropFirst(5) }
            else { flipped = nil }
            if let f = flipped, let j = boneNames.firstIndex(of: f) { mirror[i] = j }
        }
        var swapped = 0
        for v in 0 ..< vertexCount {
            let x = positions[v].x
            let side: Int = x > 0.04 ? 1 : (x < -0.04 ? -1 : 0)
            guard side != 0 else { continue }
            for k in 0 ..< 4 {
                let b = Int(boneIdx[v * 4 + k])
                guard b < boneNames.count, mirror[b] >= 0, weights[v * 4 + k] > 0 else { continue }
                let nm = boneNames[b]
                // 躯干骨没有左右之分，只有四肢链才需要判侧
                guard nm.contains("Arm") || nm.contains("Hand") || nm.contains("Shoulder") else { continue }
                let isLeft = nm.contains("_L_") || nm.hasPrefix("Left")
                if (isLeft && side < 0) || (!isLeft && side > 0) {
                    boneIdx[v * 4 + k] = UInt16(mirror[b])
                    swapped += 1
                }
            }
        }
        if ProcessInfo.processInfo.environment["VROID_WEIGHTDBG"] == "1", swapped > 0 {
            print("WEIGHTDBG \(id): 纠正左右串位的权重 \(swapped) 处")
        }

        // 诊断：每个骨「主导」了多少顶点、这些顶点的包围盒在哪。
        // 查「某块布被绑到不该绑的骨头上」时，先看哪根骨手下的顶点位置不对劲。
        if ProcessInfo.processInfo.environment["VROID_WEIGHTDBG"] == "1" {
            var owner = [Int](repeating: -1, count: vertexCount)
            for v in 0 ..< vertexCount {
                var best = -1
                var bw: Float = 0
                for k in 0 ..< 4 where weights[v * 4 + k] > bw {
                    bw = weights[v * 4 + k]
                    best = Int(boneIdx[v * 4 + k])
                }
                owner[v] = bw > 0.25 ? best : -1
            }
            var stats: [Int: (n: Int, lo: SCNVector3, hi: SCNVector3)] = [:]
            for v in 0 ..< vertexCount {
                let b = owner[v]
                guard b >= 0, b < boneNames.count else { continue }
                let p = positions[v]
                if var s = stats[b] {
                    s.n += 1
                    s.lo = SCNVector3(min(s.lo.x, p.x), min(s.lo.y, p.y), min(s.lo.z, p.z))
                    s.hi = SCNVector3(max(s.hi.x, p.x), max(s.hi.y, p.y), max(s.hi.z, p.z))
                    stats[b] = s
                } else {
                    stats[b] = (1, p, p)
                }
            }
            print("WEIGHTDBG \(id): \(stats.count) 根骨")
            var sideCount: [Int: (neg: Int, pos: Int)] = [:]
            for v in 0 ..< vertexCount {
                let b = owner[v]
                guard b >= 0 else { continue }
                var s = sideCount[b] ?? (0, 0)
                if positions[v].x < -0.04 { s.neg += 1 } else if positions[v].x > 0.04 { s.pos += 1 }
                sideCount[b] = s
            }
            for (b, s) in stats.sorted(by: { $0.value.n > $1.value.n }).prefix(14) {
                let sd = sideCount[b] ?? (0, 0)
                print(String(format: "  %-26@ n=%-5d 左%3d 右%3d  x[%.3f,%.3f] y[%.3f,%.3f] z[%.3f,%.3f]",
                             boneNames[b] as NSString, s.n, sd.neg, sd.pos,
                             s.lo.x, s.hi.x, s.lo.y, s.hi.y, s.lo.z, s.hi.z))
            }
        }

        // 这件下装是不是「一片片拼出来的」？数边界环就知道。
        //
        // 百褶裙是 40 片独立布条拼的（`N00_001_03_Bottoms` 有 42 个边界环，其中 40 个
        // 是 17 个顶点的竖条），片与片之间留 2~3mm 的缝 —— 从侧面正交看过去能直接
        // 看穿到腿，渲染里就是裙子正中间一块露皮肤的三角形。
        //
        // 直筒裙、长裤是整片闭合的筒，边界只有腰口、裙摆、裤脚，两三个环。
        // 所以「边界环 > 10」就是「分片拼的」，下面那些补漏处理只对它做。
        //
        // 早先不分青红皂白给所有下装都加内衬，裤子直接被撕成一条条破洞 —— 内衬是
        // 外层的副本，裤子这种紧贴身体的形状，副本和身体互相穿插，法线方向再准
        // 也挡不住某些面翻到外面来。
        var stripBuilt = false
        if lined {
            var edgeCount: [UInt64: Int] = [:]
            func ekey(_ a: UInt32, _ b: UInt32) -> UInt64 {
                let p = UInt64(a), q = UInt64(b)
                return p < q ? (p << 32 | q) : (q << 32 | p)
            }
            for t in stride(from: 0, to: indices.count, by: 3) {
                for (a, b) in [(indices[t], indices[t + 1]),
                               (indices[t + 1], indices[t + 2]),
                               (indices[t + 2], indices[t])] {
                    edgeCount[ekey(a, b), default: 0] += 1
                }
            }
            // 边界边两端的顶点做并查集，连通块个数就是边界环个数
            var parent = [Int](repeating: -1, count: vertexCount)
            func find(_ x: Int) -> Int {
                var r = x
                while parent[r] >= 0 { r = parent[r] }
                var c = x
                while parent[c] >= 0 { let n = parent[c]; parent[c] = r; c = n }
                return r
            }
            func union(_ a: Int, _ b: Int) {
                let ra = find(a), rb = find(b)
                guard ra != rb else { return }
                if parent[ra] > parent[rb] { parent[ra] = rb } else {
                    if parent[ra] == parent[rb] { parent[ra] -= 1 }
                    parent[rb] = ra
                }
            }
            let boundaryEdgeCount = edgeCount.values.filter { $0 == 1 }.count
            for (key, n) in edgeCount where n == 1 {
                union(Int(key >> 32), Int(key & 0xFFFF_FFFF))
            }
            var hasBoundary = [Bool](repeating: false, count: vertexCount)
            for (key, n) in edgeCount where n == 1 {
                hasBoundary[Int(key >> 32)] = true
                hasBoundary[Int(key & 0xFFFF_FFFF)] = true
            }
            var loops = 0
            for v in 0 ..< vertexCount where hasBoundary[v] && find(v) == v { loops += 1 }
            stripBuilt = loops >= 10
            if ProcessInfo.processInfo.environment["VROID_LOOPS"] == "1" {
                print(String(format: "  LOOPS %@ edges=%d loops=%d strip=%d",
                             id, boundaryEdgeCount, loops, stripBuilt ? 1 : 0))
            }
        }

        // 内衬：把同一张网格**沿法线内缩 5mm**、法线翻转，塞在布料里面。
        //
        // 百褶裙是 40 片独立布条拼的（`N00_001_03_Bottoms` 有 42 个边界环，其中 40 个
        // 是 17 个顶点的竖条），片与片之间留 2~3mm 的缝 —— 从侧面正交看过去能直接
        // 看穿到腿，渲染里就是裙子正中间一块露皮肤的三角形。真实裙子有内衬，
        // 这里补一层：透过缝看进去是同样颜色的布，不再是皮肤。
        //
        // 内缩方向必须是**顶点法线**，不能是「绕身体竖轴按比例缩」。早先按半径缩，
        // 裙子（轴对称）没问题，裤子就完蛋：裤腿的轴不在身体中轴上，一缩整条腿
        // 从内侧翻到外面，裤子被撕成一条条破洞。沿法线内缩对任何形状都成立。
        //
        // 内衬自己也要留在素体外面，否则缝还在、内衬却钻进身体，皮肤照样透出来。
        var totalVerts = vertexCount
        if stripBuilt {
            let base = vertexCount
            // 内缩量：5mm 只够藏住 2~3mm 的片缝，但下面那道 weld 会把内衬顶点往
            // 相邻内衬顶点上并，褶子密的地方累积下来能漂出去 2mm —— 内衬就从裙面
            // 里探出一条 2px 的品红细线（短上衣下摆处最明显）。放到 9mm 留足余量。
            let inset: CGFloat = CGFloat(Double(ProcessInfo.processInfo.environment["VROID_INSET"] ?? "") ?? 0.009)
            for i in 0 ..< base {
                var p = positions[i]
                let n = normals[i]
                let len = (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot()
                if len > 0.0001 {
                    let k: CGFloat = inset / len
                    p = SCNVector3(p.x - n.x * k, p.y - n.y * k, p.z - n.z * k)
                }
                if let body = bodyProfile {
                    p = Self.clearOfBody(p, body: body, margin: 0.0015)
                }
                positions.append(p)
                let nn = normals[i]
                normals.append(SCNVector3(-nn.x, -nn.y, -nn.z))
                uvs.append(uvs[i])
            }
            // 内衬和外层是等距复制品，缝的位置一模一样，正对着看两层缝重合，还是
            // 能一路看穿。把内衬里相距 < 4.5mm 的顶点并到一处，缝就被自己填上了；
            // 内衬是藏起来的，褶子被焊平也无所谓。
            Self.weld(&positions, from: base,
                      radius: CGFloat(Double(ProcessInfo.processInfo.environment["VROID_WELD"] ?? "") ?? 0.0045))
            for v in 0 ..< base {
                for k in 0 ..< 4 {
                    weights.append(weights[v * 4 + k])
                    boneIdx.append(boneIdx[v * 4 + k])
                }
            }
            var lining = [UInt32]()
            lining.reserveCapacity(indices.count)
            for t in stride(from: 0, to: indices.count, by: 3) {
                lining.append(indices[t] + UInt32(base))
                lining.append(indices[t + 2] + UInt32(base))
                lining.append(indices[t + 1] + UInt32(base))
            }
            indices += lining
            totalVerts = positions.count
        }

        // 素体下限：下装不许跑到身体里面去。
        //
        // 零件是按 F00/M00 体型做的，素体是 N00，腰围差近 1cm。只靠 shell 外扩 6mm
        // 补不上这个差 —— 百褶裙腰头前后只有 0.079，而 N00 的腰是 0.09，裙子直接
        // 陷进身体里，侧看裙腰上留一块皮肤色的三角。这里用素体自己的轮廓做下限。
        //
        // **只对下装生效**：素体轮廓是 T-pose 量的，手臂水平伸在 y≈1.25、x 到 0.34，
        // 套到上衣上会把胸口顶点推到 0.34，衣服直接炸开。
        if let body = bodyProfile, stripBuilt {
            let margin = CGFloat(Double(ProcessInfo.processInfo.environment["VROID_FLOOR"] ?? "") ?? 0.014)
            for i in 0 ..< vertexCount {
                positions[i] = Self.clearOfBody(positions[i], body: body, margin: margin)
            }
        }

        // 内壁剖面：上装靠它知道「衣腔有多大」。必须放在上面所有几何修改之后，
        // 否则上衣罩住的是"改之前"的下装。
        let profile = buildProfile(positions, minY: loY, maxY: hiY)

        let wData = weights.withUnsafeBufferPointer { Data(buffer: $0) }
        let iData = boneIdx.withUnsafeBufferPointer { Data(buffer: $0) }

        let weightSource = SCNGeometrySource(
            data: wData, semantic: .boneWeights, vectorCount: totalVerts,
            usesFloatComponents: true, componentsPerVector: 4,
            bytesPerComponent: 4, dataOffset: 0, dataStride: 16
        )
        let indexSource = SCNGeometrySource(
            data: iData, semantic: .boneIndices, vectorCount: totalVerts,
            usesFloatComponents: false, componentsPerVector: 4,
            bytesPerComponent: 2, dataOffset: 0, dataStride: 8
        )

        return Mesh(
            id: id,
            boneNames: boneNames,
            vertexCount: totalVerts,
            triangleCount: indices.count / 3,
            minY: loY,
            maxY: hiY,
            hemRadius: hemR,
            torsoHemY: torsoHem,
            profile: profile,
            mtoon: mtoon,
            positionSource: SCNGeometrySource(vertices: positions),
            normalSource: SCNGeometrySource(normals: normals),
            uvSource: SCNGeometrySource(textureCoordinates: uvs),
            weightSource: weightSource,
            indexSource: indexSource,
            element: SCNGeometryElement(indices: indices, primitiveType: .triangles)
        )
    }
}

// MARK: - 骨架绑定

/// 把零件网格绑到一套已经加载好的 VRM 骨架上。
///
/// 只在初始化时扫一遍骨骼与逆绑定矩阵，之后每次换装只是查表 + 建蒙皮节点。
final class VRoidPartBinder {

    /// 骨名 → 节点（VRM 自带骨骼）
    private let skeleton: [String: SCNNode]
    /// 骨名 → 逆绑定矩阵（VRM 权威值）
    private let inverseBind: [String: NSValue]
    /// 零件挂载点：与 VRM 自己的蒙皮节点同级、恒等变换
    private let attachParent: SCNNode

    /// 骨架里出现的骨名集合，用于映射时判断候选是否存在
    private let boneNames: Set<String>
    /// VRM 自带蒙皮的 skeleton 根。零件的 skinner 必须指向同一个根，蒙皮才会生效。
    private let skeletonRoot: SCNNode?

    init?(modelRoot: SCNNode) {
        var bones: [String: SCNNode] = [:]
        var skinNode: SCNNode?

        var stack: [SCNNode] = [modelRoot]
        while let node = stack.popLast() {
            if let name = node.name, !name.isEmpty, bones[name] == nil {
                bones[name] = node
            }
            if node.skinner != nil, skinNode == nil {
                skinNode = node
            }
            stack.append(contentsOf: node.childNodes)
        }

        guard let ref = skinNode, let skin = ref.skinner, let parent = ref.parent else { return nil }
        skeletonRoot = skin.skeleton
        var ibm: [String: NSValue] = [:]
        if let transforms = skin.boneInverseBindTransforms {
            for (i, b) in skin.bones.enumerated() where i < transforms.count {
                if let name = b.name { ibm[name] = transforms[i] }
            }
        }
        guard !ibm.isEmpty else { return nil }

        skeleton = bones
        inverseBind = ibm
        boneNames = Set(ibm.keys)
        attachParent = parent
    }

    /// 骨架是否就是 VRoid 的 J_Bip 命名（不是的话零件没法绑）
    var isVRoidSkeleton: Bool {
        boneNames.contains("J_Bip_C_Hips")
    }

    // MARK: 骨名换算

    /// 零件骨名 → VRM 骨名。
    ///
    /// 规则来自实测：VRoid 的 `.mesh` 里引用的骨有 692 处，用下面几条能 100% 落地。
    private func mapBone(_ name: String) -> String? {
        if boneNames.contains(name) { return name }

        var n = name
        if n.hasPrefix("$Additional:") { n = String(n.dropFirst("$Additional:".count)) }
        if boneNames.contains(n) { return n }

        if n.hasPrefix("J_Adj_") {
            // J_Adj_L_UpperLeg1 → J_Bip_L_UpperLeg1 →（没有就）J_Bip_L_UpperLeg
            let bip = "J_Bip_" + n.dropFirst("J_Adj_".count)
            if boneNames.contains(bip) { return bip }
            let trimmed = bip.replacingOccurrences(of: "[0-9]+$", with: "", options: .regularExpression)
            if boneNames.contains(trimmed) { return trimmed }
            // VRoid 的高级面部骨（Cheek / Chin / FaceTop…）在普通 VRM 里没有，统一挂头
            if trimmed.contains("Face") || trimmed.contains("Head") { return "J_Bip_C_Head" }
            return nil
        }

        // 帽子 / 眼镜 / 尾巴这类可选骨，VRM 里不存在，挂到头
        if n.hasPrefix("J_Opt_") { return "J_Bip_C_Head" }

        if n.hasPrefix("J_Sec_") {
            // 布料次级骨（裙摆 / 袖口 / 兜帽）在 VRM 里没有独立骨，
            // 按部位并到最近的主骨。代价是没有布料摆动，但不会飞出去。
            if n.contains("Skirt") || n.contains("TopsUpperLeg") || n.contains("Hood") {
                return "J_Bip_C_Hips"
            }
            if n.contains("Sleeve") || n.contains("TopsUpperArm") || n.contains("TopsLowerArm") {
                return n.contains("_L_") ? "J_Bip_L_LowerArm" : "J_Bip_R_LowerArm"
            }
            return "J_Bip_C_Hips"
        }

        if n.contains("PartOrigin") { return "J_Bip_C_Hips" }
        return nil
    }

    // MARK: 建节点

    /// 为一个零件建出可直接 `addChildNode` 的蒙皮节点。
    /// - Parameter tint: 基础色。零件本身是白模，颜色全靠这里染。
    func makeNode(part: String, tint: NSColor, textureKey: String? = nil) -> SCNNode? {
        guard let mesh = VRoidParts.mesh(forPart: part) else { return nil }
        return makeNode(mesh: mesh, tint: tint, diffuse: nil,
                        name: "VRoidPart:\(part)", skinned: true,
                        textureKey: textureKey)
    }

    /// 通用版本：任意来源的网格（VRoid 零件 / gogh 零件）都能绑到这套骨架上。
    /// - Parameter diffuse: 贴图。gogh 的服装自带 albedo，不再靠染色。
    /// - Parameter skinned: 是否挂 `SCNSkinner`。两类零件都传 `true`。
    ///
    ///   `.vpart` 原本是 VRoid Studio 编辑姿势（手臂下垂 45°）、骨架左右镜像导出的，
    ///   直接绑会翻。`tmp/vroid_probe/fix_parts.py` 已经在离线阶段把它们抬成 T-pose、
    ///   按位置重绑到本体骨上，所以这里的顶点、权重、骨名都跟本体的绑定姿势一致。
    ///
    ///   注意权重/索引的字节布局：`.vpart` 源文件是逐顶点交错的，离线脚本已经
    ///   重排成「先整块权重、再整块索引」，跟下面 `decode()` 的读法一致。
    /// - Parameter textureKey: 目录条目 ID。同一个零件被多个条目共用时
    ///   （乐福鞋与玛丽珍都是 `N00_001_01_Shoes`），靠它区分各自的贴图。
    func makeNode(mesh: VRoidParts.Mesh, tint: NSColor, diffuse: Any?,
                  name: String, skinned: Bool = true,
                  textureKey: String? = nil) -> SCNNode? {

        var targetNodes: [SCNNode] = []
        var targetIBMs: [NSValue] = []
        var remap = [Int](repeating: -1, count: mesh.boneNames.count)
        // 骨名塌缩（`J_Adj_*`/`J_Sec_*` → 主骨）后，多个源骨会指向同一个 VRM 骨。
        // `SCNSkinner.bones` 里出现重复节点会让 SceneKit 直接放弃蒙皮（零件停在绑定
        // 姿势、走路时袖子不跟），所以这里按节点身份去重。
        var slotOf: [ObjectIdentifier: Int] = [:]

        for (i, raw) in mesh.boneNames.enumerated() {
            guard let mapped = mapBone(raw),
                  let node = skeleton[mapped],
                  let ibm = inverseBind[mapped]
            else { continue }
            let key = ObjectIdentifier(node)
            if let existing = slotOf[key] {
                remap[i] = existing
            } else {
                let slot = targetNodes.count
                slotOf[key] = slot
                remap[i] = slot
                targetNodes.append(node)
                targetIBMs.append(ibm)
            }
        }
        guard !targetNodes.isEmpty else { return nil }

        // 顶点权重重映射：同一根骨合并、重新归一化。
        // 不重映射的话，塌缩掉的骨会让顶点停在绑定姿势（腿抬起来裤子不跟）。
        let vc = mesh.vertexCount
        var weights = [Float](repeating: 0, count: vc * 4)
        var indices = [UInt16](repeating: 0, count: vc * 4)

        // 先把原始权重读出来（几何源里的 Data 不好随机访问，重新从 mesh 解一遍不划算，
        // 所以解码阶段已经保留了数组——这里通过 SCNGeometrySource 的 data 取）
        let srcWeights = mesh.weightSource.data
        let srcIndices = mesh.indexSource.data

        let hipsIndex = targetNodes.firstIndex { $0.name == "J_Bip_C_Hips" } ?? 0

        srcWeights.withUnsafeBytes { wRaw in
            srcIndices.withUnsafeBytes { iRaw in
                let w = wRaw.bindMemory(to: Float.self)
                let b = iRaw.bindMemory(to: UInt16.self)
                for v in 0 ..< vc {
                    var acc: [Int: Float] = [:]
                    var any = false
                    for k in 0 ..< 4 {
                        let weight = w[v * 4 + k]
                        guard weight > 0 else { continue }
                        let src = Int(b[v * 4 + k])
                        guard src >= 0, src < remap.count, remap[src] >= 0 else { continue }
                        acc[remap[src], default: 0] += weight
                        any = true
                    }
                    if !any { acc[hipsIndex] = 1 }
                    let top = acc.sorted { $0.value > $1.value }.prefix(4)
                    let sum = top.reduce(Float(0)) { $0 + $1.value }
                    var slot = 0
                    for (bone, weight) in top {
                        weights[v * 4 + slot] = sum > 0 ? weight / sum : 0
                        indices[v * 4 + slot] = UInt16(bone)
                        slot += 1
                    }
                }
            }
        }

        let wData = weights.withUnsafeBufferPointer { Data(buffer: $0) }
        let iData = indices.withUnsafeBufferPointer { Data(buffer: $0) }
        let weightSource = SCNGeometrySource(
            data: wData, semantic: .boneWeights, vectorCount: vc,
            usesFloatComponents: true, componentsPerVector: 4,
            bytesPerComponent: 4, dataOffset: 0, dataStride: 16
        )
        // `.boneIndices` 必须是 UInt16：16 位是 SceneKit 唯一接受的骨索引宽度，
        // 32 位会让多骨 skinner 被静默丢弃（见 decode() 里的注释）。
        let indexSource = SCNGeometrySource(
            data: iData, semantic: .boneIndices, vectorCount: vc,
            usesFloatComponents: false, componentsPerVector: 4,
            bytesPerComponent: 2, dataOffset: 0, dataStride: 8
        )

        // `mesh.id` 是缓存键，可能带 `#cover…` / `#lined` / `#sh…` / `#waist…` 后缀
        // （同一零件被撑开、加内衬、改腰线后会生成不同网格）。选布料花纹得用**原始
        // 零件名**，否则查不到对应的衣物条目，全部落到默认的平纹上。
        let rawPart = String(mesh.id.split(separator: "#").first ?? "")

        // 描边：同一份顶点再画一遍，沿法线外扩一点、只画背面（反向外壳）。
        //
        // 用「一个几何体两个 element」而不是「两个节点」，是因为 element 各自带材质、
        // 各自带 shaderModifiers，而节点只带一个几何体。这么做的好处是描边和本体
        // **天生同生共死**：`applyAppearance` 只要管零件节点本身（`attachedParts`）
        // 的挂上和摘下，描边自动跟着走，不用再维护一份平行的节点表 —— 早先补手臂时
        // 就因为多维护了一份 `armSkinNodes` 而漏过同步。
        //
        // 描边宽度：`_OutlineWidth` 0.075 × `outlineScale`。
        //
        // 只给**没有 albedo 的 VRoid 纯色零件**描边：
        // - gogh 那批是画过贴图的，褶子和明暗已经画在图里了，再套一层硬描边只会显脏；
        // - 眼镜不描 —— 它本来就是一圈细框，再加外壳会把镜片糊成两块黑片。
        //
        // 而 VRoid 的纯色零件正相反：整件一个颜色，没有描边就是一整块连着的白 ——
        // 也就是用户说的「纯色块」。VRoid Studio 里那些褶、领子、口袋之所以「成型」，
        // 靠的就是这条暗线把它们分开。
        let wantsOutline = diffuse == nil && !rawPart.contains("Glasses")
        let outlineWidth: Float = wantsOutline
            ? mesh.mtoon.outlineWidth * MToonShading.outlineScale
                * Float(VRoidParts.tune("VROID_OUTLINE", 1))
                * MToonShading.outlineFactor
            : 0
        let outline = MToonShading.outlineMaterial(mesh.mtoon, width: outlineWidth)

        let geometry: SCNGeometry
        if let outline {
            geometry = SCNGeometry(
                sources: [mesh.positionSource, mesh.normalSource, mesh.uvSource],
                elements: [mesh.element, mesh.element]
            )
            geometry.materials = [
                Self.material(tint: tint, part: rawPart, diffuse: diffuse, mtoon: mesh.mtoon,
                              textureKey: textureKey),
                outline,
            ]
        } else {
            geometry = SCNGeometry(
                sources: [mesh.positionSource, mesh.normalSource, mesh.uvSource],
                elements: [mesh.element]
            )
            geometry.materials = [
                Self.material(tint: tint, part: rawPart, diffuse: diffuse, mtoon: mesh.mtoon,
                              textureKey: textureKey),
            ]
        }

        let skinner = SCNSkinner(
            baseGeometry: geometry,
            bones: targetNodes,
            boneInverseBindTransforms: targetIBMs,
            boneWeights: weightSource,
            boneIndices: indexSource
        )

        // 必须把 skeleton 指成 VRM 自己那套骨架的 skeleton 根，否则 SceneKit 不会真正
        // 跑蒙皮：零件会一动不动地停在绑定姿势（走路时袖子甩不起来、抬腿裤子不跟）。
        skinner.skeleton = skeletonRoot
        let node = SCNNode(geometry: geometry)
        if skinned { node.skinner = skinner }
        node.name = name
        attachParent.addChildNode(node)
        return node
    }

    /// 贴图里带「半透明薄纱」的零件。
    ///
    /// 目前只有深蓝金纹洋装：它中缝里的那层衬里是 `add_inner_slip.py` 现造的，
    /// 图集左下那块空白里存的渐变带**带 alpha**（0.55~1.0），用来透出后面的腿。
    ///
    /// 为什么按名单而不是「有 alpha 就开」：`transparencyMode = .rgbZero` 会把
    /// 整个零件挪进 SceneKit 的透明通道（不再参与不透明批处理），对一件全是
    /// alpha=1 的衣服没有任何视觉收益，只是多一遍混合。名单里加一个零件是有
    /// 意为之的动作，不该由贴图内容悄悄决定。
    private static let sheerParts: Set<String> = ["N00_002_03_Tops"]

    /// 服装材质：白模 + 卡通着色。走 `.fragment` 而不是 `.lightingModel`
    /// （后者在本机会让整条着色器编译失败、渲染成品红，详见 `MToonShading`）。
    ///
    /// - Parameter mtoon: 这个零件从 `.vpart` 头里读出来的真实 MToon 参数。
    ///   `nil` 时退回 `MToonPart.cloth`（gogh 零件没有这份数据，走默认布料档）。
    private static func material(tint: NSColor, part: String, diffuse: Any? = nil,
                                 mtoon: MToonParams? = nil, textureKey: String? = nil) -> SCNMaterial {
        let m = SCNMaterial()
        m.name = "VRoidPart"
        m.lightingModel = .blinn
        if ProcessInfo.processInfo.environment["VROID_FABRICDBG"] == "2" {
            print("MAT part=\(part) diffuse=\(diffuse == nil ? "nil" : "yes")")
        }
        if diffuse != nil {
            // 自带 albedo 的（gogh 零件）：贴图即最终颜色，不再染色
            m.diffuse.contents = diffuse
        } else if let real = VRoidClothTex.image(item: textureKey, part: part, tint: tint) {
            // VRoid 自己画好的服装贴图（F00/M00 样例套装），已按目录色号染好。
            //
            // 这张图是**整张 UV 图集**，不是可以平铺的布料花纹，所以 wrap 必须是
            // clamp、`contentsTransform` 必须是单位阵 —— 一旦 repeat 就会把
            // 袖子的图案平铺到胸口。
            m.diffuse.contents = real
            m.diffuse.wrapS = .clamp
            m.diffuse.wrapT = .clamp
            m.diffuse.mipFilter = .linear
            m.diffuse.maxAnisotropy = 8
            if ProcessInfo.processInfo.environment["VROID_TEXDBG"] == "1" {
                print("REALTEX \(part)")
            }
        } else if ProcessInfo.processInfo.environment["VROID_FABRIC"] != "on" {
            // 没有真实贴图的零件：**平涂本色**。
            //
            // 这里曾经默认走 `fabricTexture`（程序化生成的平纹/斜纹），想让布
            // 「看起来像布」。实际效果是「纯色 + 一层规则条纹」，比纯色更假 ——
            // 纱线在 300px/m 的尺度上根本不到一个像素，能看见的只有图案本身。
            //
            // VRoid Studio 自己渲染 N00 这套衣服也是这个做法：白模 + `_Color`
            // 平涂 + MToon 明暗分界 + 描边，靠几何和描边成型，不靠贴图。
            //
            // 想回到旧行为：`VROID_FABRIC=on`。
            m.diffuse.contents = tint
        } else if let tex = VRoidParts.fabricTexture(
            tint: tint, fabric: VRoidParts.fabric(forPart: part)) {
            // 纯色零件：布料花纹染好颜色后直接当 diffuse。
            //
            // 颜色必须**烤进贴图**，不能走 `m.multiply` —— 见 `fabricTexture` 里的注释。
            let f = VRoidParts.fabric(forPart: part)
            m.diffuse.contents = tex
            m.diffuse.wrapS = .repeat
            m.diffuse.wrapT = .repeat
            m.diffuse.mipFilter = .linear
            // 各向异性开到 8：花纹都是 2–4cm 的细结构，斜着看时不开这个会糊成一片。
            m.diffuse.maxAnisotropy = 8
            let k = (VRoidParts.fabricRepeat[f] ?? 8) * VRoidParts.tune("VROID_FAB_REP", 1)
            m.diffuse.contentsTransform = SCNMatrix4MakeScale(k, k, 1)
            if ProcessInfo.processInfo.environment["VROID_FABRICDBG"] == "1" {
                print("FABRIC \(part) -> \(f.rawValue)  repeat=\(k)")
            }
        } else {
            m.diffuse.contents = tint
        }
        m.specular.contents = NSColor(calibratedWhite: 0.05, alpha: 1)
        m.shininess = 0.1
        m.isDoubleSided = true

        // 眼镜的镜片和镜框在源文件里是两个子材质（Frame / Lens），
        // 但零件格式是「一个零件一个材质」，合并后镜片会变成两块不透明黑片。
        // 整件给一点透明度，看起来才像镜片而不是眼罩。
        if part.contains("Glasses") {
            m.transparency = 0.55
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
        }

        // 半透明内衬纱。
        //
        // 两个前提必须同时成立，缺一个都看不出任何变化：
        // 1. 贴图那块的 alpha < 1（`add_inner_slip.py` 里画的 0.55~0.80 剖面）；
        // 2. 这里的 `transparencyMode = .rgbZero`。
        //    **默认的 `.aOne` 完全不看贴图 alpha**，衬里照样是一块实心布 ——
        //    第三版就是只做了第 1 步的反面（把 alpha 刷成 255），所以读作
        //    「套在裙子外面的第二条裙子」。
        //
        // 为什么只能整件开：`.vpart` 一个零件只有一个材质，内衬和外裙共用同一张
        // 图集、同一个材质，没法只给内衬设 `transparency`（那是材质级，会连外裙
        // 一起变透明）。靠「外裙 texel 的 alpha 都是 1」把外裙留在不透明观感：
        // `src*1 + dst*0` 就是 src 本身。
        //
        // `.rgbZero` 的混合式是 `SRC_ALPHA, ONE_MINUS_SRC_ALPHA`，即标准 over。
        // 所以贴图里存的是**直通色**（非预乘），预乘一遍会变成 `color*a²`，偏暗。
        //
        // `writesToDepthBuffer` 保持默认 true：外裙前后片是靠深度测试分前后的，
        // 关掉写入会让后片盖到前片上；而衬里三角形在索引里排在最后，本来就在
        // 身体（不透明通道）之后画，混合顺序天然正确。
        if VRoidPartBinder.sheerParts.contains(part),
           VRoidParts.tune("VROID_SHEER", 1) > 0 {
            m.transparencyMode = .rgbZero
            m.blendMode = .alpha
        }

        m.shaderModifiers = [.fragment: MToonShading.fragmentModifier(params: mtoon ?? .cloth)]

        // 把贴图 alpha 显式写进输出（必须**在 `shaderModifiers` 赋值之后**，
        // 否则这里读到的是 nil，替换静默失效）。
        //
        // `_output.color` 是「材质算完的颜色」，它的 alpha 那一项**不保证**
        // 等于 `_surface.diffuse.a` —— `.aOne` 时代它就是个 1。而混合阶段读的
        // 正是 `_output.color.a`，所以这一行不写，`transparencyMode` 设了也
        // 等于没设（衬里照样实心）。
        //
        // 外裙的 texel alpha 是 1，写进去等于不写；只有衬里那块的 0.55~0.80
        // 会真的参与混合。
        if VRoidPartBinder.sheerParts.contains(part),
           VRoidParts.tune("VROID_SHEER", 1) > 0,
           var src = m.shaderModifiers?[.fragment] {
            src = src.replacingOccurrences(
                of: "_output.color.rgb = toon;",
                with: "_output.color.rgb = toon;\n        "
                    + "_output.color.a = _surface.diffuse.a;"
            )
            m.shaderModifiers?[.fragment] = src
        }
        return m
    }
}
