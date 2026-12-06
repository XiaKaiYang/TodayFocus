import Foundation

/// 把 `MDSFurnitureCatalog` 的原始表解析成可摆放的家具定义。
///
/// 表里每行是 `id|名称|族|表面|宽cm|高cm|深cm|旗标`。解析只做三件事：
/// 单位换成米、尺寸夹进小屋装得下的范围、给每件算一个稳定的 seed。
/// **不做**任何美术判断 —— 长什么样是 `RoomFurnitureArt` 的事。
///
/// 2018 行只在第一次访问时解析一遍（约 3ms），之后就是查表。
enum MDSFurnitureSource {

    /// 一条原始记录。保留中文名和族，是为了家具库里能按名字搜。
    struct Record: Sendable {
        let id: String
        let name: String
        let family: RoomItemFamily
        let definition: RoomItemDefinition
    }

    static let records: [Record] = {
        var output: [Record] = []
        output.reserveCapacity(2048)

        for table in MDSFurnitureCatalog.tables {
            for rawLine in table.split(separator: "\n", omittingEmptySubsequences: true) {
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                guard !line.isEmpty, !line.hasPrefix("//") else { continue }

                let parts = line.split(separator: "|", omittingEmptySubsequences: false)
                guard parts.count == 8 else { continue }

                let id = String(parts[0])
                let name = String(parts[1])
                let family = RoomItemFamily(rawValue: String(parts[2])) ?? .prop
                let surface = parseSurface(String(parts[3]))
                guard
                    let widthCM = Double(parts[4]),
                    let heightCM = Double(parts[5]),
                    let depthCM = Double(parts[6]),
                    let flags = Int(parts[7])
                else { continue }

                // 厘米 → 米，并夹进房间**真正**装得下的范围。
                //
                // 上界必须是可摆区，也就是房间尺寸减掉两侧离墙余量。以前写死
                // 4.2 米，把 4.5 米见方的 `Carpet13` 夹小了 30 厘米 —— 碰撞框
                // 比模型小一圈，人和家具能从地毯边缘穿过去。房间尺寸将来再变，
                // 这里也跟着变，不用回来改魔数。
                let usableWidth = RoomMetrics.width - RoomMetrics.floorMargin * 2
                let usableDepth = RoomMetrics.depth - RoomMetrics.floorMargin * 2
                let width = clamp(widthCM / 100, 0.02, usableWidth)
                let height = clamp(heightCM / 100, 0.02, RoomMetrics.height)
                let depth = clamp(depthCM / 100, 0.02, usableDepth)

                let definition = RoomItemDefinition(
                    id: id,
                    kind: nil,
                    family: family,
                    surface: surface,
                    width: width,
                    height: height,
                    depth: depth,
                    collidable: flags & 4 != 0,
                    mirrorable: flags & 2 != 0,
                    colorable: flags & 1 != 0,
                    snapDegrees: surface == .wall ? 0 : 45,
                    defaultWall: surface == .wall ? .back : nil,
                    seed: seed(for: id)
                )

                output.append(Record(id: id, name: name, family: family, definition: definition))
            }
        }
        return output
    }()

    static let definitions: [RoomItemDefinition] = records.map(\.definition)

    static let names: [String: String] = Dictionary(
        records.map { ($0.id, $0.name) },
        uniquingKeysWith: { first, _ in first }
    )

    /// 每个族有多少件。家具库的分栏计数用它。
    static let countsByFamily: [RoomItemFamily: Int] = records.reduce(into: [:]) { result, record in
        result[record.family, default: 0] += 1
    }

    static func records(in family: RoomItemFamily) -> [Record] {
        records.filter { $0.family == family }
    }

    /// 名称搜索。空查询返回全量 —— 家具库刚打开时就是"全都在"。
    static func search(_ keyword: String, in family: RoomItemFamily? = nil) -> [Record] {
        let trimmed = keyword.trimmingCharacters(in: .whitespaces).lowercased()
        return records.filter { record in
            if let family, record.family != family { return false }
            guard !trimmed.isEmpty else { return true }
            return record.name.lowercased().contains(trimmed)
                || record.id.contains(trimmed)
        }
    }

    // MARK: - 解析辅助

    private static func parseSurface(_ raw: String) -> RoomSurfaceKind {
        // 挂载方式在提取阶段就由几何判定好了，这里如实映射。
        // 早期版本把 ceiling 一律降级成 wall，结果 28 件吸顶灯被钉在墙面上。
        switch raw {
        case "floor": .floor
        case "ceiling": .ceiling
        default: .wall
        }
    }

    private static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(max(value, low), high)
    }

    /// 稳定 seed：同一个 id 永远同一个值，所以配色不会在重建时跳。
    private static func seed(for id: String) -> UInt32 {
        var hash: UInt32 = 2_166_136_261
        for byte in id.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16_777_619
        }
        return hash
    }
}
