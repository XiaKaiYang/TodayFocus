import AppKit
import Foundation

// MARK: - VRoid 真实服装贴图
//
// 背景：换装用的 51 个零件来自 VRoid 的 N00 基础套装，它的 albedo 是一张
// 8×8 的 1 位占位图（78 字节）—— 也就是说**这套衣服本来就是纯色的**，
// VRoid Studio 自己渲染出来也是「一个平涂色 + MToon 描边」。
//
// 为了让布看起来像布，早先程序化生成了一层平纹/斜纹贴图，结果变成
// 「纯色 + 条纹」，比纯色更假。真正的解法是拿 VRoid 自己的画好的 albedo：
// 另外两套样例角色（F00 / M00）的服装是逐像素画出来的 —— 百褶裙的褶、
// 衬衫的门襟、鞋底的分界都在图里。
//
// 这些图由 `tmp/vroid_probe/pack_cloth_tex.py` 打进 `VRoidClothTex.bin`：
//
//     magic "VTEX0001"
//     u32 count
//     count × { u32 nameLen + name(utf8) + u32 size + png }
//
// 键是零件名（`N00_001_01_Tops`），不是目录条目 ID。值是**8 位灰度明度图**，
// 不是彩色 albedo —— 那批 albedo 大半是白衬衫，直接当颜色用会把目录里配好的
// 色号全部抹平，还会让共用同一条网格的两个条目（`bottom_sailor_skirt` 与
// `bottom_pleated_long`）长得一模一样。颜色在 `image(forPart:tint:)` 里乘上去。
//
// UV 能不能通用：实测同序号（`F00_001_01_Tops` ↔ `N00_001_01_Tops`）掩膜完全
// 重合（IoU 1.00）；不同款之间 0.35~0.93，打包脚本按 IoU 缩放明暗强度 ——
// 配得准就满强度，配得勉强只留一点层次，避免贴图里的分界线横着压在腰上。
enum VRoidClothTex {

    private struct Archive {
        let data: Data
        /// flags: 0 = 明度图（要乘色号）；1 = 全彩（原样用，手绘的那几件）
        var entries: [String: (offset: Int, size: Int, flags: UInt8)] = [:]
    }

    /// 源码树回退路径，方便不重新打包就能改图调试
    private static let sourceBinaryURL: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/VRoidClothTex.bin")
    }()

    private static let archive: Archive? = {
        var url = Bundle.main.url(forResource: "VRoidClothTex", withExtension: "bin")
        if url == nil { url = sourceBinaryURL }
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        guard data.count > 12, data.prefix(8) == Data("VTEX0002".utf8) else { return nil }

        var a = Archive(data: data)
        let count = Int(a.data.u32(at: 8))
        var off = 12
        for _ in 0 ..< count {
            let nameLen = Int(a.data.u32(at: off)); off += 4
            guard off + nameLen <= a.data.count else { break }
            let name = String(decoding: a.data[off ..< off + nameLen], as: UTF8.self)
            off += nameLen
            guard off < a.data.count else { break }
            let flags = a.data[off]; off += 1
            let size = Int(a.data.u32(at: off)); off += 4
            guard off + size <= a.data.count else { break }
            a.entries[name] = (off, size, flags)
            off += size
        }
        return a
    }()

    private nonisolated(unsafe) static let cache = NSCache<NSString, NSImage>()

    static var statusDescription: String {
        guard let a = archive else { return "VRoidClothTex.bin 未找到" }
        return "VRoidClothTex.bin 已加载：\(a.entries.count) 张，\(a.data.count / 1024 / 1024) MB"
    }

    static func hasTexture(forPart part: String) -> Bool {
        guard ProcessInfo.processInfo.environment["VROID_TEX"] != "0" else { return false }
        return archive?.entries[part] != nil
    }

    /// 按**条目 ID → 零件名**的顺序查贴图。
    ///
    /// 为什么要有条目这一级：同一个零件会被多个条目共用（`N00_001_01_Shoes`
    /// 既做乐福鞋也做玛丽珍），只按零件查的话，给玛丽珍手绘一双粉色鞋，
    /// 乐福鞋会跟着一起变粉。所以手绘的那几件以条目 ID 为键存，
    /// 找不到再退回零件级的明度图。
    static func hasTexture(item: String?, part: String) -> Bool {
        guard ProcessInfo.processInfo.environment["VROID_TEX"] != "0",
              let a = archive else { return false }
        if let item, a.entries[item] != nil { return true }
        return a.entries[part] != nil
    }

    /// 取某零件的真实服装贴图，并按目录色号染好色。没有就返回 nil，调用方退回平涂。
    ///
    /// 包里存的是**明度图**（灰度），不是彩色 albedo —— 原因见
    /// `tmp/vroid_probe/pack_cloth_tex.py` 的注释，一句话：这批 albedo 大半是
    /// 白衬衫，直接当颜色用会把橙色卫衣变成白卫衣，还会让共用同一条网格的两个
    /// 条目长得一模一样。所以颜色在这里乘上去，结构（领口、门襟、褶、鞋底分界）
    /// 从明度图里来。
    ///
    /// 染色手法和 `VRoidParts.fabricTexture` 一致：`NSGraphicsContext` 上盖一层
    /// 色块走 `.multiply`。不能用 `SCNMaterial.multiply` —— 那是混合属性，对
    /// `blendMode = .replace` 的实体表面等于没写。
    static func image(item: String?, part: String, tint: NSColor) -> NSImage? {
        guard hasTexture(item: item, part: part), let a = archive else { return nil }
        let key: String
        if let item, a.entries[item] != nil { key = item } else { key = part }
        guard let e = a.entries[key] else { return nil }

        let blob = a.data.subdata(in: e.offset ..< e.offset + e.size)
        guard let src0 = NSImage(data: blob) else { return nil }

        // 手绘的全彩贴图：直接返回，不染色。
        // 这几件是多色的（奶油白 + 天蓝扣子 + 粉裙身），乘一层色号会把它们
        // 全压成同一个色相，等于白画。
        if e.flags == 1 {
            let ck = "\(key)|full" as NSString
            if let hit = cache.object(forKey: ck) { return hit }
            cache.setObject(src0, forKey: ck)
            return src0
        }

        let ck = "\(key)|\(tint.hexString)" as NSString
        if let hit = cache.object(forKey: ck) { return hit }

        guard let tiff = src0.tiffRepresentation,
              let src = NSBitmapImageRep(data: tiff)
        else { return nil }

        let w = src.pixelsWide, h = src.pixelsHigh
        guard w > 0, h > 0,
              let dst = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: dst)
        else { return nil }

        let rect = NSRect(x: 0, y: 0, width: w, height: h)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        src.draw(in: rect)
        tint.set()
        rect.fill(using: .multiply)
        NSGraphicsContext.restoreGraphicsState()

        let out = NSImage(size: NSSize(width: w, height: h))
        out.addRepresentation(dst)
        cache.setObject(out, forKey: ck)
        return out
    }
}

private extension NSColor {
    /// `#RRGGBB`，只用来做缓存键
    var hexString: String {
        let c = usingColorSpace(.sRGB) ?? self
        return String(format: "#%02X%02X%02X",
                      Int((c.redComponent * 255).rounded()),
                      Int((c.greenComponent * 255).rounded()),
                      Int((c.blueComponent * 255).rounded()))
    }
}

private extension Data {
    func u32(at offset: Int) -> UInt32 {
        guard offset + 4 <= count else { return 0 }
        return withUnsafeBytes { raw -> UInt32 in
            let b = raw.bindMemory(to: UInt8.self)
            return UInt32(b[offset])
                | (UInt32(b[offset + 1]) << 8)
                | (UInt32(b[offset + 2]) << 16)
                | (UInt32(b[offset + 3]) << 24)
        }
    }
}
