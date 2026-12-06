import SwiftUI

/// 家具库。
///
/// 收录小屋原生可摆放家具（`RoomCatalog.native`）与从 MDS 复刻的 2018 件家具，
/// 玩家已拥有的家具（在 `ownedFurnitureIDs` 中或已摆放在房间内）会标注五角星（`star.fill`）并优先排在前面。
struct RoomFurnitureLibrary: View {
    @ObservedObject var viewModel: HomeGameViewModel
    @ObservedObject var editor: RoomEditor
    var onClose: () -> Void

    @State private var keyword = ""
    @State private var family: RoomItemFamily?

    static let allRecords: [MDSFurnitureSource.Record] = {
        let fixtureRecords = RoomFixture.all.map { spec in
            MDSFurnitureSource.Record(
                id: spec.itemID,
                name: spec.name,
                family: spec.family,
                definition: spec.definition
            )
        }
        let nativeRecords = RoomCatalog.native.map { def in
            MDSFurnitureSource.Record(
                id: def.id,
                name: RoomCatalog.displayName(for: def.id),
                family: def.family,
                definition: def
            )
        }
        return fixtureRecords + nativeRecords + MDSFurnitureSource.records
    }()

    static let countsByFamily: [RoomItemFamily: Int] = allRecords.reduce(into: [:]) { result, record in
        result[record.family, default: 0] += 1
    }

    private let columns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            searchField
            familyStrip
            Divider().overlay(HomePalette.cream.swiftUIColor.opacity(0.10))
            itemGrid
            footer
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(HomePalette.deepInk.swiftUIColor.opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(HomePalette.cream.swiftUIColor.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.4), radius: 18, y: 6)
    }

    // MARK: - 头部

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(HomePalette.lamp.swiftUIColor)
            Text("家具库")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.9))
            Text("\(Self.allRecords.count)")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(HomePalette.lamp.swiftUIColor.opacity(0.75))

            Spacer(minLength: 0)

            HStack(spacing: 3) {
                Image(systemName: "star.fill")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(HomePalette.lamp.swiftUIColor)
                Text("已拥有")
                    .font(.system(size: 8.5, weight: .medium, design: .rounded))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.55))
            }

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.55))
                    .frame(width: 20, height: 20)
                    .background(
                        Circle().fill(HomePalette.cream.swiftUIColor.opacity(0.07))
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private var searchField: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.4))
            TextField("搜索家具名称，如 双人床 / 沙发 / 显示器", text: $keyword)
                .textFieldStyle(.plain)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.92))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(HomePalette.cream.swiftUIColor.opacity(0.07))
        )
    }

    // MARK: - 分类条

    private var familyStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                familyChip(nil)
                ForEach(RoomItemFamily.allCases.sorted { $0.shelfOrder < $1.shelfOrder }) { item in
                    familyChip(item)
                }
            }
            .padding(.vertical, 1)
        }
        .frame(height: 26)
    }

    private func familyChip(_ item: RoomItemFamily?) -> some View {
        let selected = family == item
        let count = item.map { Self.countsByFamily[$0] ?? 0 }
            ?? Self.allRecords.count
        let title = item?.title ?? "全部"

        return Button {
            family = item
        } label: {
            HStack(spacing: 3) {
                if let item {
                    Image(systemName: item.symbol)
                        .font(.system(size: 8, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                Text("\(count)")
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .opacity(0.6)
            }
            .foregroundStyle(
                selected
                    ? HomePalette.deepInk.swiftUIColor
                    : HomePalette.cream.swiftUIColor.opacity(0.78)
            )
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        selected
                            ? HomePalette.lamp.swiftUIColor
                            : HomePalette.cream.swiftUIColor.opacity(0.06)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 列表

    private var items: [MDSFurnitureSource.Record] {
        let base = family.map { fam in Self.allRecords.filter { $0.family == fam } } ?? Self.allRecords
        let trimmed = keyword.trimmingCharacters(in: .whitespaces).lowercased()
        let filtered: [MDSFurnitureSource.Record]
        if trimmed.isEmpty {
            filtered = base
        } else {
            filtered = base.filter { record in
                record.id.contains(trimmed)
                    || record.name.lowercased().contains(trimmed)
            }
        }
        // 已拥有的家具排在前面，方便直接看到带有五角星的家具
        return filtered.sorted { lhs, rhs in
            let lOwned = viewModel.isFurnitureOwned(lhs.id)
            let rOwned = viewModel.isFurnitureOwned(rhs.id)
            if lOwned != rOwned {
                return lOwned && !rOwned
            }
            return false
        }
    }

    private var itemGrid: some View {
        ScrollView(showsIndicators: true) {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(items, id: \.id) { record in
                    itemCard(record)
                }
            }
            .padding(.trailing, 2)
        }
    }

    private func itemCard(_ record: MDSFurnitureSource.Record) -> some View {
        let definition = record.definition
        let count = editor.layout.all(itemID: record.id).count
        let isOwned = viewModel.isFurnitureOwned(record.id)
        let isWall = definition.surface == .wall

        return Button {
            viewModel.placeRoomItem(record.id)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                // 模型预览放最上面、占满卡片宽度 —— 玩家已拥有的家具在右上角打上五角星。
                ZStack(alignment: .topTrailing) {
                    MDSFurnitureThumbnailView(itemID: record.id, height: 74)
                        .frame(maxWidth: .infinity)

                    if isOwned {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(HomePalette.lamp.swiftUIColor)
                            .padding(4)
                            .background(
                                Circle()
                                    .fill(HomePalette.deepInk.swiftUIColor.opacity(0.82))
                            )
                            .padding(4)
                    }
                }

                HStack(spacing: 3) {
                    if isOwned {
                        Image(systemName: "star.fill")
                            .font(.system(size: 7.5, weight: .bold))
                            .foregroundStyle(HomePalette.lamp.swiftUIColor)
                    }
                    Text(record.name)
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.9))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if count > 0 {
                        Text("×\(count)")
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundStyle(HomePalette.lamp.swiftUIColor.opacity(0.9))
                    }
                }
                HStack(spacing: 3) {
                    Image(systemName: isWall ? "rectangle.on.rectangle" : "shippingbox.fill")
                        .font(.system(size: 6.5, weight: .bold))
                        .foregroundStyle(HomePalette.lamp.swiftUIColor.opacity(0.55))
                    Text(sizeLabel(definition))
                        .font(.system(size: 7.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.36))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(HomePalette.cream.swiftUIColor.opacity(isOwned ? 0.09 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(
                        isOwned
                            ? HomePalette.lamp.swiftUIColor.opacity(0.32)
                            : HomePalette.cream.swiftUIColor.opacity(0.07),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .help("\(record.name)\(isOwned ? " · ★ 已拥有" : "") · \(sizeLabel(definition)) · \(record.family.title)")
    }

    /// 尺寸直接印在卡片上。玩家挑家具时"多宽"比"叫什么"更有用 ——
    /// 名字是 MDS 里的原始名（Bed11、Mattress 2 这种），尺寸才是真信息。
    private func sizeLabel(_ definition: RoomItemDefinition) -> String {
        let w = Int((definition.width * 100).rounded())
        let h = Int((definition.height * 100).rounded())
        let d = Int((definition.depth * 100).rounded())
        return "\(w)×\(h)×\(d)"
    }

    private var footer: some View {
        HStack(spacing: 4) {
            Image(systemName: "hand.tap.fill")
                .font(.system(size: 8, weight: .bold))
            Text("共 \(items.count) 件 · 点一下摆进屋里")
                .font(.system(size: 8.5, weight: .medium, design: .rounded))
            Spacer(minLength: 0)
        }
        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.34))
    }
}
