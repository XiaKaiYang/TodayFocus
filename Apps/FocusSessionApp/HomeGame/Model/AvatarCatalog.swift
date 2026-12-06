import AppKit
import Foundation
import SwiftUI

// MARK: - 换装分类

enum AvatarItemCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case tops
    case bottoms
    case shoes
    case socks
    case accessories
    case hair
    case face

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tops: "上装"
        case .bottoms: "下装"
        case .shoes: "鞋履"
        case .socks: "袜饰"
        case .accessories: "配饰"
        case .hair: "发型"
        case .face: "妆容"
        }
    }

    var iconName: String {
        switch self {
        case .tops: "tshirt.fill"
        case .bottoms: "figure.walk"
        case .shoes: "shoeprints.fill"
        case .socks: "foot.fill"
        case .accessories: "sparkles"
        case .hair: "comb.fill"
        case .face: "eyes"
        }
    }
}

// MARK: - 换装部件模型

struct AvatarWardrobeItem: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let title: String
    let category: AvatarItemCategory
    let subCategory: String
    let description: String
    let texSrc: String?
    let colorTex: String?
    let accentColor: String
    let textureFile: String?
    let colorTextureFile: String?
    let thumbnailFile: String?

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case category
        case subCategory
        case description
        case texSrc = "tex_src"
        case colorTex = "color_tex"
        case accentColor = "accent_color"
        case textureFile = "texture_file"
        case colorTextureFile = "color_texture_file"
        case thumbnailFile = "thumbnail_file"
    }

    var accentNSColor: NSColor {
        let hex = accentColor.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: UInt64
        switch hex.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (120, 120, 140)
        }
        return NSColor(
            srgbRed: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: 1.0
        )
    }

    var accentSwiftUIColor: Color {
        Color(nsColor: accentNSColor)
    }
}

// MARK: - 预设灵感套装

struct AvatarWardrobePreset: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let title: String
    let tagline: String
    let top: String
    let bottom: String
    let shoes: String
    let socks: String
    let accessory: String
    let hair: String
    let hairColor: String
    let eye: String
}

// MARK: - 资产目录服务

final class AvatarCatalogService: ObservableObject, @unchecked Sendable {
    static let shared = AvatarCatalogService()

    @Published private(set) var items: [AvatarWardrobeItem] = []
    @Published private(set) var presets: [AvatarWardrobePreset] = []

    private var itemsByID: [String: AvatarWardrobeItem] = [:]
    private var imageCache = NSCache<NSString, NSImage>()

    init() {
        loadCatalog()
    }

    private func loadCatalog() {
        // 尝试从应用 Bundle 读取
        var catalogURL: URL?
        if let bundleURL = Bundle.main.url(forResource: "AvatarCatalog", withExtension: "json") {
            catalogURL = bundleURL
        } else if let subURL = Bundle.main.url(forResource: "AvatarCatalog", withExtension: "json", subdirectory: "AvatarCustomization") {
            catalogURL = subURL
        } else {
            // 本地开发回退路径
            let devPath = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Resources/AvatarCustomization/AvatarCatalog.json")
                .path
            if FileManager.default.fileExists(atPath: devPath) {
                catalogURL = URL(fileURLWithPath: devPath)
            }
        }

        guard let url = catalogURL,
              let data = try? Data(contentsOf: url)
        else {
            print("⚠️ [AvatarCatalogService] 未找到 AvatarCatalog.json，使用内置保底条目")
            return
        }

        do {
            struct CatalogPayload: Decodable {
                let items: [AvatarWardrobeItem]
                let presets: [AvatarWardrobePreset]
            }
            let payload = try JSONDecoder().decode(CatalogPayload.self, from: data)
            self.items = payload.items
            self.presets = payload.presets
            self.itemsByID = Dictionary(uniqueKeysWithValues: payload.items.map { ($0.id, $0) })
        } catch {
            print("❌ [AvatarCatalogService] 解析 AvatarCatalog.json 失败: \(error)")
        }

        mergeGoghCatalog()
    }

    /// 合并 gogh 素材目录（`GoghCatalog.json`）。
    ///
    /// gogh 那套是另一份独立导出：396 件服装里有 318 件是真正的网格，
    /// 由 `tmp/gogh_probe/build_gogh.py` 打包成 `GoghParts.bin`，
    /// 这里只负责把它们的名称/缩略图/主色挂到换装界面上。
    /// 两个目录的 id 前缀不同（`gogh_`），不会撞车。
    private func mergeGoghCatalog() {
        var urls: [URL] = []
        if let u = Bundle.main.url(forResource: "GoghCatalog", withExtension: "json",
                                   subdirectory: "AvatarCustomization") {
            urls.append(u)
        }
        if let u = Bundle.main.url(forResource: "GoghCatalog", withExtension: "json") {
            urls.append(u)
        }
        let devPath = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/AvatarCustomization/GoghCatalog.json")
            .path
        if FileManager.default.fileExists(atPath: devPath) {
            urls.append(URL(fileURLWithPath: devPath))
        }

        struct GoghPayload: Decodable {
            let items: [AvatarWardrobeItem]
            let presets: [AvatarWardrobePreset]?
        }

        for url in urls {
            guard let data = try? Data(contentsOf: url),
                  let payload = try? JSONDecoder().decode(GoghPayload.self, from: data),
                  !payload.items.isEmpty
            else { continue }

            let known = Set(items.map(\.id))
            let fresh = payload.items.filter { !known.contains($0.id) }
            items.append(contentsOf: fresh)
            for item in fresh { itemsByID[item.id] = item }

            let knownPresets = Set(presets.map(\.id))
            for p in payload.presets ?? [] where !knownPresets.contains(p.id) {
                presets.append(p)
            }
            print("✅ [AvatarCatalogService] 合并 gogh 目录：\(fresh.count) 件，套装 \(payload.presets?.count ?? 0) 套")
            return
        }
    }

    func item(id: String) -> AvatarWardrobeItem? {
        itemsByID[id]
    }

    func items(for category: AvatarItemCategory) -> [AvatarWardrobeItem] {
        items.filter { $0.category == category }
    }

    /// 获取部件的缩略图图片
    func thumbnail(for itemID: String) -> NSImage? {
        let cacheKey = "thumb_\(itemID)" as NSString
        if let cached = imageCache.object(forKey: cacheKey) {
            return cached
        }

        guard let item = item(id: itemID),
              let thumbFile = item.thumbnailFile
        else { return nil }

        var fileURL: URL?
        // 1. App Bundle 探测
        if let url = Bundle.main.url(forResource: thumbFile, withExtension: nil) {
            fileURL = url
        } else if let url = Bundle.main.url(forResource: thumbFile, withExtension: nil, subdirectory: "AvatarCustomization/thumbnails") {
            fileURL = url
        } else {
            // 2. 本地开发目录探测
            let devPath = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Resources/AvatarCustomization/thumbnails/\(thumbFile)")
                .path
            if FileManager.default.fileExists(atPath: devPath) {
                fileURL = URL(fileURLWithPath: devPath)
            }
        }

        guard let url = fileURL, let img = NSImage(contentsOf: url) else { return nil }
        imageCache.setObject(img, forKey: cacheKey)
        return img
    }

    /// 获取部件的高清纹理图片
    func texture(for itemID: String) -> NSImage? {
        let cacheKey = "tex_\(itemID)" as NSString
        if let cached = imageCache.object(forKey: cacheKey) {
            return cached
        }

        guard let item = item(id: itemID) else { return nil }
        let fileName = item.colorTextureFile ?? item.textureFile
        guard let name = fileName else { return nil }

        var fileURL: URL?
        if let url = Bundle.main.url(forResource: name, withExtension: nil) {
            fileURL = url
        } else if let url = Bundle.main.url(forResource: name, withExtension: nil, subdirectory: "AvatarCustomization/textures") {
            fileURL = url
        } else {
            let devPath = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Resources/AvatarCustomization/textures/\(name)")
                .path
            if FileManager.default.fileExists(atPath: devPath) {
                fileURL = URL(fileURLWithPath: devPath)
            }
        }

        guard let url = fileURL, let img = NSImage(contentsOf: url) else { return nil }
        imageCache.setObject(img, forKey: cacheKey)
        return img
    }
}
