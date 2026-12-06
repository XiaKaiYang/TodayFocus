import AppKit
import SwiftUI

// MARK: - 换装界面模式

enum AvatarWardrobeMode {
    case create
    case edit

    var confirmTitle: String {
        switch self {
        case .create: "开始生活"
        case .edit: "保存并穿戴"
        }
    }

    var confirmIcon: String {
        switch self {
        case .create: "house.lodge.fill"
        case .edit: "checkmark"
        }
    }
}

// MARK: - 六个分组

/// 更衣室的六个一级分组。
///
/// 前五组决定「这个人长什么样、穿什么」，最后一组决定「画面什么调子」。
/// 服装是个大组，内部再分上装/下装/鞋履/袜饰四格 —— 参考界面上「下装」就是
/// 服装组里的一个子页。
enum WardrobeGroup: String, CaseIterable, Identifiable {
    case face
    case hair
    case body
    case outfit
    case accessory
    case style

    var id: String { rawValue }

    var title: String {
        switch self {
        case .face: "面部"
        case .hair: "发型"
        case .body: "体型"
        case .outfit: "服装"
        case .accessory: "饰品"
        case .style: "视觉风格"
        }
    }

    var icon: String {
        switch self {
        case .face: "eye.fill"
        case .hair: "comb.fill"
        case .body: "figure.stand"
        case .outfit: "tshirt.fill"
        case .accessory: "sparkles"
        case .style: "paintbrush.pointed.fill"
        }
    }

    var subtitle: String {
        switch self {
        case .face: "眼瞳与肤色"
        case .hair: "发型与发色"
        case .body: "身高与体格"
        case .outfit: "套装 · 上装 · 下装 · 鞋履 · 袜饰"
        case .accessory: "帽子、兽耳与领结"
        case .style: "描边、阴影与背景"
        }
    }
}

/// 服装组里的子格。
///
/// `set` 是**整套**那一格：它不对应任何单品分类，点一下同时换掉上装、下装、
/// 鞋履、袜饰、饰品（还会带上发色和瞳色），数据来自 `AvatarCatalog.json` 的
/// `presets`。其余四格才是单品。
///
/// 放在第一位是有意的：进「服装」先看到的是「这一整套长什么样」，再往下才是
/// 逐件微调。原先套装只是「预设」页签上方一条横向胶囊，既和单品列表挤在一起、
/// 又容易被当成「只换当前这一格」。
enum OutfitSlot: String, CaseIterable, Identifiable {
    case set
    case tops
    case bottoms
    case shoes
    case socks

    var id: String { rawValue }

    /// 套装没有单品分类 —— 返回 nil，调用方据此走另一条渲染路径。
    var category: AvatarItemCategory? {
        switch self {
        case .set: nil
        case .tops: .tops
        case .bottoms: .bottoms
        case .shoes: .shoes
        case .socks: .socks
        }
    }

    var title: String {
        switch self {
        case .set: "套装"
        case .tops: "上装"
        case .bottoms: "下装"
        case .shoes: "鞋履"
        case .socks: "袜饰"
        }
    }
}

/// 列表页签：精选 / 全部
enum WardrobeListTab: String, CaseIterable, Identifiable {
    case preset
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .preset: "预设"
        case .custom: "自定义"
        }
    }
}

// MARK: - 浅色主题

/// 更衣室用一套**浅色**配色，和房间里的深色木质调分开。
///
/// 参考界面是浅灰底 + 白面板 + 蓝框选中。刻意不用 `HomePalette`：那套是给
/// 沉浸式房间配的暖深色，用在密集列表上会显得很重。
private enum Studio {
    static let page = Color(red: 0.949, green: 0.949, blue: 0.961)   // #F2F2F5
    static let panel = Color.white
    static let rail = Color(red: 0.973, green: 0.973, blue: 0.980)
    static let card = Color(red: 0.949, green: 0.949, blue: 0.961)
    static let line = Color(red: 0.886, green: 0.886, blue: 0.902)
    static let ink = Color(red: 0.114, green: 0.114, blue: 0.122)     // #1D1D1F
    static let ink2 = Color(red: 0.525, green: 0.525, blue: 0.545)
    static let ink3 = Color(red: 0.702, green: 0.702, blue: 0.718)
    static let accent = Color(red: 0.039, green: 0.518, blue: 1.0)    // #0A84FF
}

// MARK: - 角色换装更衣室主视图

struct AvatarWardrobeView: View {
    let mode: AvatarWardrobeMode
    let initialAppearance: CharacterAppearance
    let onConfirm: (CharacterAppearance) -> Void
    let onCancel: () -> Void

    @State private var draft: CharacterAppearance
    @State private var activeGroup: WardrobeGroup = .outfit
    @State private var activeSlot: OutfitSlot = .set
    @State private var listTab: WardrobeListTab = .preset
    @State private var cameraMode: PreviewCameraMode = .fullBody

    @StateObject private var catalogService = AvatarCatalogService.shared

    /// 离屏快照模式。`ImageRenderer` 渲不出 `ScrollView` 里的懒加载内容（列表会整块空白），
    /// 所以快照时换成不滚动的直排。**只给 `WardrobeSnapshot` 用**，正常运行永远 false。
    let snapshotMode: Bool

    init(
        mode: AvatarWardrobeMode = .edit,
        initialAppearance: CharacterAppearance,
        onConfirm: @escaping (CharacterAppearance) -> Void,
        onCancel: @escaping () -> Void,
        snapshotMode: Bool = false,
        snapshotGroup: WardrobeGroup = .outfit,
        snapshotSlot: OutfitSlot = .set
    ) {
        self.mode = mode
        self.initialAppearance = initialAppearance
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        self.snapshotMode = snapshotMode
        _draft = State(initialValue: initialAppearance)
        _activeGroup = State(initialValue: snapshotGroup)
        _activeSlot = State(initialValue: snapshotSlot)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture {
                    if mode == .edit { onCancel() }
                }

            HStack(spacing: 0) {
                groupRail
                Rectangle().fill(Studio.line).frame(width: 1)
                listPanel.frame(width: 396)
                Rectangle().fill(Studio.line).frame(width: 1)
                previewPanel
            }
            .frame(width: 1180, height: 762)
            .background(Studio.panel)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Studio.line, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.35), radius: 40, y: 18)
        }
    }

    // MARK: - 左：六个分组

    private var groupRail: some View {
        VStack(spacing: 2) {
            ForEach(WardrobeGroup.allCases) { group in
                groupButton(group)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 16)
        .padding(.horizontal, 8)
        .frame(width: 84)
        .frame(maxHeight: .infinity)
        .background(Studio.rail)
    }

    private func groupButton(_ group: WardrobeGroup) -> some View {
        let on = activeGroup == group
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                activeGroup = group
                listTab = .preset
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: group.icon)
                    .font(.system(size: 17, weight: .medium))
                Text(group.title)
                    .font(.system(size: 10, weight: on ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? Studio.accent : Studio.ink2)
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(on ? Studio.accent.opacity(0.10) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 中：列表

    private var listPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(activeGroup.title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Studio.ink)
                Text(activeGroup.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(Studio.ink3)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 12)

            if activeGroup == .outfit { slotBar }

            // 「套装」那一页不显示「预设 / 自定义」页签：套装本身就是一份份配好的
            // 整套，没有「自定义套装」这种东西，留着会让人点了发现毫无反应。
            if !(activeGroup == .outfit && activeSlot == .set) {
                listTabBar
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
            }

            if snapshotMode {
                // 快照模式：固定高度 + 裁切。
                //
                // 不能只写 `.frame(maxHeight: .infinity)` —— 那只是把**上限**放开，
                // 理想高度仍是内容的真实高度，于是 VStack 溢出 762，上下两端
                // （标题栏、底栏）被整个切掉。固定 545 是面板去掉标题/子格/页签/
                // 分隔线/底栏之后剩下的净高，给死值是为了让离屏渲染可预测。
                listBody
                    .frame(height: 545, alignment: .top)
                    .clipped()
                    .frame(maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    listBody
                }
            }

            Divider().overlay(Studio.line)
            actionBar
        }
    }

    /// 列表内容本体（快照和正常运行共用，区别只在外面包不包 ScrollView）
    private var listBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch activeGroup {
            case .face: faceContent
            case .hair: hairContent
            case .body: bodyContent
            case .outfit: outfitContent
            case .accessory: accessoryContent
            case .style: styleContent
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    /// 服装组的四个子格
    private var slotBar: some View {
        HStack(spacing: 4) {
            ForEach(OutfitSlot.allCases) { slot in
                let on = activeSlot == slot
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) { activeSlot = slot }
                } label: {
                    Text(slot.title)
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Studio.ink : Studio.ink2)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(on ? Studio.card : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color(red: 0.965, green: 0.965, blue: 0.973))
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    private var listTabBar: some View {
        HStack(spacing: 0) {
            ForEach(WardrobeListTab.allCases) { tab in
                let on = listTab == tab
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) { listTab = tab }
                } label: {
                    Text(tab.title)
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Studio.ink : Studio.ink2)
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(on ? Studio.panel : Color.clear)
                                .shadow(color: on ? Color.black.opacity(0.10) : .clear, radius: 2, y: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Studio.card)
        )
    }

    // MARK: 面部

    private var faceContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("肤色")
            swatchRow(
                SkinTone.allCases.map { ($0.title, CharacterRenderer.skinColors(for: $0).light, draft.skin == $0) },
                action: { idx in draft.skin = SkinTone.allCases[idx] }
            )
            sectionTitle("眼瞳")
            itemGrid(category: .face)
        }
    }

    // MARK: 发型

    private var hairContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("发色")
            swatchRow(
                HairColor.allCases.map {
                    ($0.title, CharacterRenderer.hairColors(for: $0).light, draft.hairColor == $0)
                },
                action: { idx in
                    let hc = HairColor.allCases[idx]
                    draft.hairColor = hc
                    draft.selectedHairColorHex = hexString(for: CharacterRenderer.hairColors(for: hc).light)
                }
            )
            sectionTitle("发型")
            itemGrid(category: .hair)
        }
    }

    // MARK: 体型

    private var bodyContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            if listTab == .preset {
                sectionTitle("整体体型")
                LazyVGrid(columns: twoColumns, spacing: 10) {
                    ForEach(BodyPreset.allCases) { p in
                        optionCard(
                            title: p.title,
                            detail: p.detail,
                            icon: p.icon,
                            selected: draft.bodyHeight == p.height && draft.bodyBuild == p.build
                        ) {
                            draft.bodyHeight = p.height
                            draft.bodyBuild = p.build
                        }
                    }
                }
            } else {
                sectionTitle("身高")
                LazyVGrid(columns: twoColumns, spacing: 10) {
                    ForEach(BodyHeight.allCases, id: \.rawValue) { h in
                        optionCard(
                            title: h.title,
                            detail: String(format: "×%.2f", h.scale),
                            icon: "ruler",
                            selected: draft.bodyHeight == h
                        ) { draft.bodyHeight = h }
                    }
                }
                sectionTitle("体格")
                LazyVGrid(columns: twoColumns, spacing: 10) {
                    ForEach(BodyBuild.allCases, id: \.rawValue) { b in
                        optionCard(
                            title: b.title,
                            detail: String(format: "横向 ×%.2f", b.girth),
                            icon: "figure.stand",
                            selected: draft.bodyBuild == b
                        ) { draft.bodyBuild = b }
                    }
                }
            }
            Text("体型通过整体缩放实现 —— 这套 VRM 没有身体形态的变形目标，只有表情。范围控制在 ±6%，再大会切头切脚或让衣服穿模。")
                .font(.system(size: 10))
                .foregroundStyle(Studio.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 服装

    private var outfitContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            if activeSlot == .set {
                setContent
            } else if let category = activeSlot.category {
                sectionTitle(activeSlot.title)
                itemGrid(category: category, allowNone: activeSlot == .socks)
            }
        }
    }

    // MARK: 服装 · 套装

    /// 一页全是「整体的一套」。
    ///
    /// 点一张卡不是换一件，而是把 `CharacterAppearance` 里六个槽一起改掉
    /// （上装/下装/鞋履/袜饰/饰品 + 发色 + 瞳色），和「自由混搭」是互斥的两种状态。
    private var setContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("整套搭配")
            Text("点一张卡整套换上：上装、下装、鞋履、袜饰、饰品，连发色和瞳色一起换。之后还能到上装/下装里逐件微调。")
                .font(.system(size: 10))
                .foregroundStyle(Studio.ink3)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(columns: twoColumns, spacing: 10) {
                ForEach(visibleSets) { preset in
                    setCard(preset)
                }
            }

            if activePresetID == nil {
                HStack(spacing: 6) {
                    Image(systemName: "hand.point.up.left.fill")
                        .font(.system(size: 10))
                    Text("当前是自由混搭 —— 身上的搭配对不上任何一套。")
                        .font(.system(size: 10))
                }
                .foregroundStyle(Studio.ink3)
                .padding(.top, 2)
            }
        }
    }

    /// 快照模式只铺前 4 套（两行）。离屏渲染没有滚动条，全铺会把底栏挤出去。
    private var visibleSets: [AvatarWardrobePreset] {
        snapshotMode ? Array(catalogService.presets.prefix(4)) : catalogService.presets
    }

    /// 这套里每一格有没有东西，用来画卡片底部那排小标签。
    private func setPieces(_ preset: AvatarWardrobePreset) -> [(String, Bool)] {
        [
            ("上装", preset.top != "none"),
            ("下装", preset.bottom != "none"),
            ("鞋履", preset.shoes != "none"),
            ("袜饰", preset.socks != "none"),
            ("饰品", preset.accessory != "none"),
        ]
    }

    /// 套装卡。和单品卡的区别不只是尺寸 —— 单品卡是「一张图 + 打勾」，
    /// 套装卡要让人一眼看出**里面包含哪几件**，所以底下带一排槽位标签。
    private func setCard(_ preset: AvatarWardrobePreset) -> some View {
        let on = activePresetID == preset.id
        let pieces = setPieces(preset)
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) { applyPreset(preset) }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 0)
                        .fill(Studio.card)
                    // 用上装的图当代表 —— 一套里最占面积的就是它。
                    if let thumb = catalogService.thumbnail(for: preset.top) {
                        Image(nsImage: thumb)
                            .resizable()
                            .scaledToFit()
                            .padding(6)
                    } else {
                        Image(systemName: "tshirt.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(Studio.ink3)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if on {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Studio.accent)
                            .background(Circle().fill(Color.white).padding(1))
                            .padding(6)
                    }
                }
                .frame(height: 104)

                VStack(alignment: .leading, spacing: 3) {
                    Text(preset.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(on ? Studio.accent : Studio.ink)
                        .lineLimit(1)
                    Text(preset.tagline)
                        .font(.system(size: 9))
                        .foregroundStyle(Studio.ink3)
                        .lineLimit(2)
                        // 固定高度是为了让同一行的卡片标题/标签对齐；给 30 是因为
                        // 9pt 两行实测要 ~26pt，写 24 会把第二行裁掉半个字。
                        .frame(height: 30, alignment: .top)
                    HStack(spacing: 3) {
                        ForEach(pieces.indices, id: \.self) { i in
                            let piece = pieces[i]
                            Text(piece.0)
                                .font(.system(size: 8, weight: piece.1 ? .medium : .regular))
                                .foregroundStyle(piece.1 ? Studio.ink2 : Studio.ink3.opacity(0.45))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1.5)
                                .background(
                                    Capsule().fill(piece.1 ? Studio.card : Color.clear)
                                )
                        }
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 7)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(on ? Studio.accent : Studio.line.opacity(0.6), lineWidth: on ? 2 : 1)
            )
            .help("\(preset.title) · \(preset.tagline)\n整套换上（含发色与瞳色）")
        }
        .buttonStyle(.plain)
    }

    private func applyPreset(_ preset: AvatarWardrobePreset) {
        preset.apply(to: &draft) { catalogService.item(id: $0)?.accentColor }
    }

    // MARK: 饰品

    private var accessoryContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            itemGrid(category: .accessories, allowNone: true)
        }
    }

    // MARK: 视觉风格

    private var styleContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            if listTab == .preset {
                sectionTitle("风格方案")
                LazyVGrid(columns: twoColumns, spacing: 10) {
                    ForEach(StylePreset.allCases) { p in
                        optionCard(
                            title: p.title,
                            detail: p.detail,
                            icon: p.icon,
                            selected: draft.outlineWeight == p.outline
                                && draft.shadeMood == p.shade
                                && draft.backdrop == p.backdrop
                        ) {
                            draft.outlineWeight = p.outline
                            draft.shadeMood = p.shade
                            draft.backdrop = p.backdrop
                        }
                    }
                }
            } else {
                sectionTitle("描边")
                LazyVGrid(columns: twoColumns, spacing: 10) {
                    ForEach(OutlineWeight.allCases, id: \.rawValue) { o in
                        optionCard(title: o.title, detail: o == .off ? "无" : String(format: "×%.1f", o.multiplier),
                                   icon: "pencil.tip", selected: draft.outlineWeight == o) {
                            draft.outlineWeight = o
                        }
                    }
                }
                sectionTitle("阴影")
                LazyVGrid(columns: twoColumns, spacing: 10) {
                    ForEach(ShadeMood.allCases, id: \.rawValue) { m in
                        optionCard(title: m.title, detail: String(format: "分界 %+.2f", m.shiftDelta),
                                   icon: "circle.lefthalf.filled", selected: draft.shadeMood == m) {
                            draft.shadeMood = m
                        }
                    }
                }
                sectionTitle("背景")
                LazyVGrid(columns: twoColumns, spacing: 10) {
                    ForEach(PreviewBackdrop.allCases, id: \.rawValue) { b in
                        optionCard(title: b.title, detail: "", icon: "square.fill",
                                   selected: draft.backdrop == b) { draft.backdrop = b }
                    }
                }
            }
            Text("描边取自 VRoid 素材的 _OutlineWidth（0.075）；阴影作用在 _ShadeShift 上，只影响服装，不动脸和皮肤。")
                .font(.system(size: 10))
                .foregroundStyle(Studio.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - 通用小组件

    private var twoColumns: [GridItem] {
        [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    }

    private func sectionTitle(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Studio.ink2)
    }

    private func swatchRow(
        _ items: [(String, PixelColor, Bool)],
        action: @escaping (Int) -> Void
    ) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                Button { action(idx) } label: {
                    VStack(spacing: 5) {
                        Circle()
                            .fill(item.1.swiftUIColor)
                            .frame(width: 26, height: 26)
                            .overlay(
                                Circle().stroke(
                                    item.2 ? Studio.accent : Studio.line,
                                    lineWidth: item.2 ? 2 : 1
                                )
                            )
                        Text(item.0)
                            .font(.system(size: 9))
                            .foregroundStyle(item.2 ? Studio.ink : Studio.ink2)
                    }
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    /// 两列纯图卡片。选中态是蓝框 + 左下角打勾，和参考界面一致。
    @ViewBuilder
    private func itemGrid(category: AvatarItemCategory, allowNone: Bool = false) -> some View {
        let all = catalogService.items(for: category)
        let shown = listTab == .preset ? curated(all, category: category) : all
        // 快照只铺前 8 件（四行）：离屏渲染没有滚动条，全铺会把内容撑爆、把标题栏
        // 和底栏挤出可视区。真机运行不受影响。
        let visible = snapshotMode ? Array(shown.prefix(8)) : shown
        // 用 `let _ =` 而不是裸语句：这是 @ViewBuilder 的 body，裸 `if` 会被当成视图
        let _ = snapshotMode ? printGrid(visible, category) : ()

        LazyVGrid(columns: twoColumns, spacing: 10) {
            if allowNone {
                noneCard(category: category)
            }
            ForEach(visible) { item in
                itemCard(item)
            }
        }
    }

    /// 快照模式下的取景清单（调试用）
    private func printGrid(_ items: [AvatarWardrobeItem], _ category: AvatarItemCategory) {
        print("SNAPGRID \(category.rawValue): "
              + items.map { "\($0.id)=\($0.thumbnailFile ?? "-")" }.joined(separator: ", "))
    }

    private func itemCard(_ item: AvatarWardrobeItem) -> some View {
        let on = isItemSelected(item)
        return Button {
            withAnimation(.easeInOut(duration: 0.14)) { selectItem(item) }
        } label: {
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Studio.card)

                if let thumb = catalogService.thumbnail(for: item.id) {
                    Image(nsImage: thumb)
                        .resizable()
                        .scaledToFit()
                        .padding(6)
                } else {
                    Image(systemName: item.category.iconName)
                        .font(.system(size: 26))
                        .foregroundStyle(item.accentSwiftUIColor)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if on {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Studio.accent)
                        .background(Circle().fill(Color.white).padding(1))
                        .padding(7)
                }
            }
            .frame(height: 168)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(on ? Studio.accent : Studio.line.opacity(0.6), lineWidth: on ? 2 : 1)
            )
            .help("\(item.title) · \(item.subCategory)\n\(item.description)")
        }
        .buttonStyle(.plain)
    }

    private func noneCard(category: AvatarItemCategory) -> some View {
        let on: Bool = {
            switch category {
            case .socks: draft.selectedSocksID == "none"
            case .accessories: draft.selectedAccessoryID == "none"
            default: false
            }
        }()
        return Button {
            withAnimation(.easeInOut(duration: 0.14)) {
                if category == .socks { draft.selectedSocksID = "none" }
                if category == .accessories { draft.selectedAccessoryID = "none" }
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Studio.card)
                VStack(spacing: 6) {
                    Image(systemName: "slash.circle")
                        .font(.system(size: 22))
                        .foregroundStyle(Studio.ink3)
                    Text("不穿")
                        .font(.system(size: 11))
                        .foregroundStyle(Studio.ink2)
                }
            }
            .frame(height: 168)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(on ? Studio.accent : Studio.line.opacity(0.6), lineWidth: on ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    /// 文字选项卡（体型/视觉风格用）
    private func optionCard(
        title: String,
        detail: String,
        icon: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.14)) { action() }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 13))
                        .foregroundStyle(selected ? Studio.accent : Studio.ink3)
                    Spacer()
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Studio.accent)
                    }
                }
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Studio.ink)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 10))
                        .foregroundStyle(Studio.ink3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Studio.accent.opacity(0.06) : Studio.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(selected ? Studio.accent : Studio.line.opacity(0.6), lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 右：预览

    private var previewPanel: some View {
        VStack(spacing: 0) {
            ZStack {
                backdropView
                Character3DPreviewView(appearance: draft, cameraMode: cameraMode)
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .padding(.bottom, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            cameraBar
        }
        .background(backdropView)
    }

    @ViewBuilder
    private var backdropView: some View {
        switch draft.backdrop {
        case .light: Studio.page
        case .warm: Color(red: 0.976, green: 0.961, blue: 0.937)
        case .ink: Color(red: 0.114, green: 0.114, blue: 0.133)
        case .studio: Color(red: 0.910, green: 0.914, blue: 0.925)
        }
    }

    private var cameraBar: some View {
        HStack(spacing: 6) {
            ForEach(PreviewCameraMode.allCases) { m in
                let on = cameraMode == m
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { cameraMode = m }
                } label: {
                    Text(m.rawValue)
                        .font(.system(size: 11, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Studio.ink : Studio.ink2)
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background(
                            Capsule().fill(on ? Studio.panel : Color.clear)
                        )
                        .overlay(
                            Capsule().stroke(on ? Color.clear : Studio.line, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Text("按住拖拽可 360° 旋转")
                .font(.system(size: 10))
                .foregroundStyle(Studio.ink3)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Studio.panel)
        .overlay(Rectangle().fill(Studio.line).frame(height: 1), alignment: .top)
    }

    // MARK: - 底栏操作

    private var actionBar: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { randomizeOutfit() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "dice.fill").font(.system(size: 11))
                    Text("灵感随机").font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(Studio.ink2)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Studio.card)
                )
            }
            .buttonStyle(.plain)

            Spacer()

            if mode == .edit {
                Button {
                    onCancel()
                } label: {
                    Text("取消")
                        .font(.system(size: 12))
                        .foregroundStyle(Studio.ink2)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                }
                .buttonStyle(.plain)
            }

            Button {
                onConfirm(draft)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: mode.confirmIcon).font(.system(size: 11, weight: .semibold))
                    Text(mode.confirmTitle).font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(AppSurfaceTheme.invertedText)
                .padding(.horizontal, 16)
                .frame(height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Studio.accent)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // MARK: - 逻辑

    /// 当前穿的是哪套「灵感套装」——**由穿搭本身反推**，不再单独存一个状态。
    ///
    /// 早先这里是个 `@State`，初值写死 `"preset_ivy_academic"`。那套预设属于 VRoid
    /// 那批已被删掉的纯色块服装（见 `HomeProfile.currentWardrobeRevision` 第 4 版），
    /// 目录里早就没有这个 id 了，于是镜子下面永远显示「自由随心混搭」、套装胶囊也
    /// 永远不高亮 —— 死 id 一个，还得在七八个按钮里手写 `activePresetID = nil`
    /// 来维护它。改成从 `draft` 反推以后：打开衣柜时身上正好是某套预设，它自己就
    /// 亮；手动换掉任何一件，自然退回「自由随心混搭」，一个赋值都不用写。
    private var activePresetID: String? {
        catalogService.presets.first { preset in
            preset.top == draft.selectedTopID
                && preset.bottom == draft.selectedBottomID
                && preset.shoes == draft.selectedShoesID
                && preset.socks == draft.selectedSocksID
                && preset.accessory == draft.selectedAccessoryID
        }?.id
    }

    /// 「预设」页签的精选口径：套装预设里用到的单品，加目录前 8 件。
    ///
    /// 为什么不只取套装里那些：VRoid 那批 51 件几乎不出现在套装里，只按套装取，
    /// 「预设」页签会空到只有两三件，看起来像坏了。
    private func curated(_ all: [AvatarWardrobeItem], category: AvatarItemCategory) -> [AvatarWardrobeItem] {
        var ids = Set<String>()
        for p in catalogService.presets {
            switch category {
            case .tops: ids.insert(p.top)
            case .bottoms: ids.insert(p.bottom)
            case .shoes: ids.insert(p.shoes)
            case .socks: ids.insert(p.socks)
            case .accessories: ids.insert(p.accessory)
            case .hair: ids.insert(p.hair)
            case .face: ids.insert(p.eye)
            }
        }
        ids.remove("none")
        let picked = all.filter { ids.contains($0.id) }
        let head = Array(all.prefix(8))
        var seen = Set(picked.map(\.id))
        var out = picked
        for it in head where !seen.contains(it.id) {
            seen.insert(it.id)
            out.append(it)
        }
        return out
    }

    private func isItemSelected(_ item: AvatarWardrobeItem) -> Bool {
        switch item.category {
        case .tops: return draft.selectedTopID == item.id
        case .bottoms: return draft.selectedBottomID == item.id
        case .shoes: return draft.selectedShoesID == item.id
        case .socks: return draft.selectedSocksID == item.id
        case .accessories: return draft.selectedAccessoryID == item.id
        case .hair: return draft.selectedHairID == item.id
        case .face: return draft.selectedEyeID == item.id
        }
    }

    private func selectItem(_ item: AvatarWardrobeItem) {
        // 注意：下面这些 `contains(...)` 是给 VRoid 那批老单品（`top_casual_hoodie`
        // 之类）留的兼容分支。衣柜里现在同时有两批：gogh 的 id 形如 `gogh_00108`，
        // 一个关键词都命中不了，会落到 `else` 分支；VRoid 那批的 id 能命中，比如
        // `bottom_pleated_mini` → `.skirt`。
        //
        // 命中与否都不影响穿什么：`TopStyle` / `BottomStyle` 这些 legacy 枚举只影响
        // **程序化生成的身体底层**（没有 VRM 资产时的 Q 版回退），真正的衣服是
        // 挂在骨架上的网格，由 `selectedTopID` 那组字符串决定。
        switch item.category {
        case .tops:
            draft.selectedTopID = item.id
            if item.id.contains("sweater") { draft.top = .sweater }
            else if item.id.contains("hoodie") { draft.top = .hoodie }
            else if item.id.contains("cardigan") { draft.top = .cardigan }
            else { draft.top = .shirt }

        case .bottoms:
            draft.selectedBottomID = item.id
            if item.id.contains("mini") || item.id.contains("skirt") { draft.bottom = .skirt }
            else if item.id.contains("shorts") || item.id.contains("bermuda") { draft.bottom = .shorts }
            else { draft.bottom = .trousers }

        case .shoes:
            draft.selectedShoesID = item.id

        case .socks:
            draft.selectedSocksID = item.id

        case .accessories:
            draft.selectedAccessoryID = item.id
            if item.id.contains("glasses") { draft.accessory = .glasses }
            else if item.id.contains("cat_ear") || item.id.contains("rabbit_ear") { draft.accessory = .bow }
            else if item.id.contains("hat") { draft.accessory = .beret }
            else { draft.accessory = .none }

        case .hair:
            draft.selectedHairID = item.id
            if item.id.contains("twintail") { draft.hairStyle = .ponytail }
            else if item.id.contains("bob") { draft.hairStyle = .bob }
            else if item.id.contains("crop") { draft.hairStyle = .crop }
            else if item.id.contains("waves") { draft.hairStyle = .waves }
            else if item.id.contains("buns") { draft.hairStyle = .buns }
            else if item.id.contains("curls") { draft.hairStyle = .curls }

        case .face:
            draft.selectedEyeID = item.id
            // 瞳色跟目录条目的 accent_color 走（`__map__` 里没有 eye_* 条目，
            // 光换 id 渲染器是查不到颜色的）
            draft.selectedEyeColorHex = item.accentColor
        }
    }

    private func randomizeOutfit() {
        if let top = catalogService.items(for: .tops).randomElement() { draft.selectedTopID = top.id }
        if let bot = catalogService.items(for: .bottoms).randomElement() { draft.selectedBottomID = bot.id }
        if let shoe = catalogService.items(for: .shoes).randomElement() { draft.selectedShoesID = shoe.id }
        if let sock = catalogService.items(for: .socks).randomElement() { draft.selectedSocksID = sock.id }
        if let acc = (catalogService.items(for: .accessories) + [nil]).randomElement() {
            draft.selectedAccessoryID = acc?.id ?? "none"
        }
        if let hair = catalogService.items(for: .hair).randomElement() { draft.selectedHairID = hair.id }
        if let eye = catalogService.items(for: .face).randomElement() {
            draft.selectedEyeID = eye.id
            draft.selectedEyeColorHex = eye.accentColor
        }
    }

    private func hexString(for color: PixelColor) -> String {
        String(format: "#%02X%02X%02X", color.red, color.green, color.blue)
    }
}

// MARK: - 体型预设

/// 三套整体体型。参考界面里「预设」页签给的就是这种成套选项，
/// 「自定义」页签才把身高和体格拆开调。
enum BodyPreset: String, CaseIterable, Identifiable {
    case petiteSlim
    case standard
    case tallCurvy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .petiteSlim: "娇小纤细"
        case .standard: "自然标准"
        case .tallCurvy: "高挑丰盈"
        }
    }

    var detail: String {
        switch self {
        case .petiteSlim: "身高 ×0.94 · 横向 ×0.94"
        case .standard: "身高 ×1.00 · 横向 ×1.00"
        case .tallCurvy: "身高 ×1.06 · 横向 ×1.07"
        }
    }

    var icon: String {
        switch self {
        case .petiteSlim: "arrow.down.right"
        case .standard: "equal"
        case .tallCurvy: "arrow.up.right"
        }
    }

    var height: BodyHeight {
        switch self {
        case .petiteSlim: .petite
        case .standard: .standard
        case .tallCurvy: .tall
        }
    }

    var build: BodyBuild {
        switch self {
        case .petiteSlim: .slim
        case .standard: .standard
        case .tallCurvy: .curvy
        }
    }
}

// MARK: - 视觉风格预设

enum StylePreset: String, CaseIterable, Identifiable {
    case anime
    case graphic
    case sketch
    case night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .anime: "清新动漫"
        case .graphic: "浓郁漫画"
        case .sketch: "素净线稿"
        case .night: "夜色描金"
        }
    }

    var detail: String {
        switch self {
        case .anime: "标准描边 · 柔和阴影 · 浅灰底"
        case .graphic: "粗描边 · 硬朗阴影 · 暖白底"
        case .sketch: "细描边 · 标准阴影 · 影棚底"
        case .night: "标准描边 · 硬朗阴影 · 墨黑底"
        }
    }

    var icon: String {
        switch self {
        case .anime: "sun.max"
        case .graphic: "scribble"
        case .sketch: "pencil.tip"
        case .night: "moon.stars"
        }
    }

    var outline: OutlineWeight {
        switch self {
        case .anime: .normal
        case .graphic: .bold
        case .sketch: .thin
        case .night: .normal
        }
    }

    var shade: ShadeMood {
        switch self {
        case .anime: .soft
        case .graphic: .hard
        case .sketch: .normal
        case .night: .hard
        }
    }

    var backdrop: PreviewBackdrop {
        switch self {
        case .anime: .light
        case .graphic: .warm
        case .sketch: .studio
        case .night: .ink
        }
    }
}

// MARK: - 套装 → 穿搭

extension AvatarWardrobePreset {
    /// 把这一整套写进 `appearance`。
    ///
    /// 衣柜里点套装卡、离屏快照里复现选中态，都走这一处。早先只有衣柜一处实现，
    /// 快照要看到选中态就得再抄一遍 —— 以后加槽位（比如再加「外套」）时必漏一处。
    ///
    /// - Parameter eyeColor: 瞳色的实际色值。`__map__` 里没有 `eye_*` 条目，
    ///   光写 id 渲染器查不到颜色，所以颜色得从目录条目的 `accent_color` 带过来。
    func apply(to appearance: inout CharacterAppearance,
               eyeColor: (String) -> String?) {
        appearance.selectedTopID = top
        appearance.selectedBottomID = bottom
        appearance.selectedShoesID = shoes
        appearance.selectedSocksID = socks
        appearance.selectedAccessoryID = accessory
        appearance.selectedHairID = hair
        appearance.selectedHairColorHex = hairColor
        appearance.selectedEyeID = eye
        if let hex = eyeColor(eye) {
            appearance.selectedEyeColorHex = hex
        }
    }
}

// MARK: - 离屏快照（开发自查用）

/// 把更衣室界面直接栅格化成 PNG，用来在**不截图**的情况下检查版式。
///
/// 这台机器上 `screencapture` 没有录屏权限，App 内实拍做不了，所以走
/// `ImageRenderer` 这条路：跑的是真正的 `AvatarWardrobeView`，不是仿制版。
///
/// 用法：
/// ```
/// WB_SNAP_WARDROBE=/tmp/wardrobe.png /Applications/TodayFocus.app/Contents/MacOS/TodayFocus
/// ```
/// 指定分组（`face` / `hair` / `body` / `outfit` / `accessory` / `style`）：
/// ```
/// WB_SNAP_WARDROBE=/tmp/w-face.png WB_SNAP_GROUP=face …
/// ```
/// 不指定 `WB_SNAP_GROUP` 时一次输出全部六组，文件名自动加后缀。
///
/// 想看选中态（套装卡蓝框 + 打勾）：
/// ```
/// WB_SNAP_WARDROBE=/tmp/w.png WB_SNAP_GROUP=outfit WB_SNAP_PRESET=preset_midnight_gala …
/// ```
/// 服装组默认停在「套装」格；想看单品格（`set` / `tops` / `bottoms` / `shoes` / `socks`）：
/// ```
/// WB_SNAP_WARDROBE=/tmp/w-tops.png WB_SNAP_GROUP=outfit WB_SNAP_SLOT=tops …
/// ```
///
/// 注意右侧的 3D 预览是 `NSViewRepresentable`，`ImageRenderer` 渲不出来，
/// 那块会是空白 —— 这是预期的，这个钩子只看版式/配色/卡片，不看渲染结果。
@MainActor
enum WardrobeSnapshot {
    static func renderIfRequested() {
        guard let path = ProcessInfo.processInfo.environment["WB_SNAP_WARDROBE"] else { return }

        let env = ProcessInfo.processInfo.environment
        if let raw = env["WB_SNAP_GROUP"], let only = WardrobeGroup(rawValue: raw) {
            write(only, to: path)
        } else {
            // 一次出全六组，方便逐页核对
            let base = path.hasSuffix(".png") ? String(path.dropLast(4)) : path
            for group in WardrobeGroup.allCases {
                write(group, to: "\(base)-\(group.rawValue).png")
            }
        }
    }

    private static func write(_ group: WardrobeGroup, to path: String) {
        // 想看到「某套已经被选中」的样子（蓝框 + 打勾 + 底部不再提示自由混搭），
        // 传 `WB_SNAP_PRESET=preset_midnight_gala`。不传就是默认穿搭。
        var appearance = CharacterAppearance()
        if let pid = ProcessInfo.processInfo.environment["WB_SNAP_PRESET"],
           let preset = AvatarCatalogService.shared.presets.first(where: { $0.id == pid }) {
            preset.apply(to: &appearance) { id in
                AvatarCatalogService.shared.item(id: id)?.accentColor
            }
        }
        let view = AvatarWardrobeView(
            mode: .edit,
            initialAppearance: appearance,
            onConfirm: { _ in },
            onCancel: {},
            snapshotMode: true,
            snapshotGroup: group,
            snapshotSlot: ProcessInfo.processInfo.environment["WB_SNAP_SLOT"]
                .flatMap(OutfitSlot.init(rawValue:)) ?? .set
        )
        .frame(width: 1180, height: 762)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:])
        else {
            print("SNAP 渲染失败 \(group.rawValue)")
            return
        }
        do {
            try png.write(to: URL(fileURLWithPath: path))
            print("SNAP 已写入 \(path) \(rep.pixelsWide)×\(rep.pixelsHigh)")
        } catch {
            print("SNAP 写入失败 \(group.rawValue)：\(error)")
        }
    }
}
