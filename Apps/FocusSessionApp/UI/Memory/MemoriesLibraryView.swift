import SwiftUI
import FocusSessionCore

/// 记忆中枢视图（学习参考 UI：顶部个人画像卡片 + 「全部」分类文件夹网格 + 二级文档预览卡片 + 三级结构化文档阅读页）
public struct MemoriesLibraryView: View {
    @ObservedObject private var store = ExamMemoryStore.shared

    public enum NavigationRoute: Equatable {
        case root
        case folder(MemoryFolder)
        case document(MemoryDocument, parentFolder: MemoryFolder?)
    }

    @State private var route: NavigationRoute = .root
    @State private var isPresentingComposer = false
    @State private var isPresentingAuditSheet = false
    @State private var composerDefaultFolderID: String = "interests"
    @State private var toastMessage: String? = nil

    public init() {}

    public var body: some View {
        ZStack {
            AppCanvasBackground()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    switch route {
                    case .root:
                        rootMemoriesView
                    case .folder(let folder):
                        folderDetailView(folder: folder)
                    case .document(let document, let parentFolder):
                        documentDetailView(document: document, parentFolder: parentFolder)
                    }
                }
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 28)
                .padding(.top, 18)
                .padding(.bottom, 36)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = toastMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(AppSurfaceTheme.invertedText)
                    Text(toast)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.invertedText)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    Capsule()
                        .fill(AppSurfaceTheme.coralGradient)
                        .shadow(color: AppSurfaceTheme.coralGlow, radius: 8, y: 4)
                )
                .padding(.bottom, 24)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $isPresentingComposer) {
            NewMemoryDocumentSheet(
                folders: store.folders,
                initialFolderID: composerDefaultFolderID
            ) { folderID, title, sectionHeading, contentText, sourceTag in
                store.addDocument(
                    folderID: folderID,
                    title: title,
                    sectionHeading: sectionHeading,
                    contentText: contentText,
                    sourceTag: sourceTag
                )
                showToast("已保存至记忆库")
            }
        }
        .sheet(isPresented: $isPresentingAuditSheet) {
            MemoryRevisionAuditSheet(store: store) { revertedId in
                showToast("已成功回滚至版本 \(revertedId)")
            }
        }
    }

    private func showToast(_ message: String) {
        withAnimation {
            toastMessage = message
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation {
                toastMessage = nil
            }
        }
    }

    // MARK: - Card Surface Style

    private func memoryCardSurface(cornerRadius: CGFloat = 22) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color.white.opacity(0.76))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.88), lineWidth: 1)
            )
            .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.045), radius: 12, x: 0, y: 4)
    }

    private func circularIconButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.78))
                .frame(width: 30, height: 30)
                .background(
                    Circle()
                        .fill(Color.white.opacity(0.72))
                        .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 0.8))
                        .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.05), radius: 4, y: 2)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Level 1: 记忆主页 (Root View)

    private var rootMemoriesView: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Top Header: "记忆" + "待审查(如有)" + "版本审查与回滚" + "+" button
            HStack(alignment: .center, spacing: 8) {
                Text("记忆")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Spacer()

                if !store.pendingMemoryReviews.isEmpty {
                    Button {
                        isPresentingAuditSheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text("待审查 \(store.pendingMemoryReviews.count)")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(Color(red: 0.93, green: 0.59, blue: 0.28).opacity(0.18))
                        )
                        .overlay(
                            Capsule().stroke(Color(red: 0.93, green: 0.59, blue: 0.28).opacity(0.4), lineWidth: 1)
                        )
                        .foregroundStyle(Color(red: 0.82, green: 0.45, blue: 0.15))
                    }
                    .buttonStyle(.plain)
                }

                circularIconButton(systemName: "clock.arrow.circlepath") {
                    isPresentingAuditSheet = true
                }

                circularIconButton(systemName: "plus") {
                    composerDefaultFolderID = "interests"
                    isPresentingComposer = true
                }
            }
            .padding(.horizontal, 2)

            // Hero Card: 个人工作流与记忆画像卡片
            portraitHeroCard

            // Section Title: "全部"
            Text("全部")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)
                .padding(.top, 6)
                .padding(.horizontal, 2)

            // Health Full-Width Card
            healthOverviewCard

            // 2-Column Folder Grid
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 14),
                    GridItem(.flexible(), spacing: 14)
                ],
                spacing: 14
            ) {
                ForEach(store.folders) { folder in
                    folderGridCard(folder: folder)
                }
            }
        }
    }

    private var portraitHeroCard: some View {
        let portrait = store.userPortrait
        return Button {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                route = .document(portrait.fullDocument, parentFolder: nil)
            }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color(red: 0.93, green: 0.59, blue: 0.28))
                    .padding(.bottom, 2)

                Text(portrait.title)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Text(portrait.updatedLabel)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.mutedText)

                Divider()
                    .overlay(AppSurfaceTheme.sandBorder.opacity(0.45))
                    .padding(.vertical, 4)

                Text("摘要")
                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(portrait.summaryParagraphs.enumerated()), id: \.offset) { idx, paragraph in
                        Text(paragraph)
                            .font(.system(size: 13.8, weight: .regular, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.84))
                            .lineSpacing(6)
                            .lineLimit(idx == 1 ? 2 : nil)
                            .multilineTextAlignment(.leading)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(memoryCardSurface(cornerRadius: 22))
        }
        .buttonStyle(.plain)
    }

    private var healthOverviewCard: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color(red: 0.95, green: 0.36, blue: 0.40))
                        .frame(width: 34, height: 34)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(AppSurfaceTheme.invertedText)
                }
                .padding(.bottom, 2)

                Text("健康")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Text("0 条数据, 0 条记录")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.mutedText)
            }

            Spacer()

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    healthMiniMetricTile(
                        icon: "moon.fill",
                        tint: Color(red: 0.29, green: 0.62, blue: 0.90)
                    )
                    healthMiniMetricTile(
                        icon: "heart.fill",
                        tint: Color(red: 0.93, green: 0.54, blue: 0.27)
                    )
                }
                HStack(spacing: 8) {
                    healthMiniMetricTile(
                        icon: "heart.fill",
                        tint: Color(red: 0.94, green: 0.76, blue: 0.26)
                    )
                    healthMiniMetricTile(
                        icon: "figure.walk",
                        tint: Color(red: 0.30, green: 0.64, blue: 0.91)
                    )
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(memoryCardSurface(cornerRadius: 22))
    }

    private func healthMiniMetricTile(icon: String, tint: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Text("--")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.75))
        }
        .frame(width: 112, height: 54)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.92))
        )
    }

    private func folderGridCard(folder: MemoryFolder) -> some View {
        let count = store.itemCount(for: folder.id)
        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                route = .folder(folder)
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                folderIconView(kind: folder.iconKind)

                Spacer(minLength: 18)

                VStack(alignment: .leading, spacing: 5) {
                    Text(folder.title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                        .lineLimit(1)

                    Text("\(count) 项")
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.mutedText)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 132, maxHeight: 132, alignment: .leading)
            .background(memoryCardSurface(cornerRadius: 22))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func folderIconView(kind: MemoryFolderIconKind) -> some View {
        switch kind {
        case .voiceNote:
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.96), Color(red: 0.89, green: 0.94, blue: 0.99)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 34, height: 42)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.white, lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.06), radius: 4, y: 2)

                Circle()
                    .fill(Color(red: 0.18, green: 0.62, blue: 0.96).opacity(0.16))
                    .frame(width: 22, height: 22)

                Image(systemName: "mic.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(red: 0.12, green: 0.56, blue: 0.94))
            }
            .frame(width: 44, height: 42, alignment: .leading)

        case .folder, .dailyMemory:
            ZStack(alignment: .bottomLeading) {
                // Back folder tab
                UnevenRoundedRectangle(
                    topLeadingRadius: 6,
                    bottomLeadingRadius: 4,
                    bottomTrailingRadius: 4,
                    topTrailingRadius: 6
                )
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.82, green: 0.89, blue: 0.97),
                            Color(red: 0.76, green: 0.85, blue: 0.95)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 20, height: 34)
                .offset(x: 2, y: -2)

                // Back folder upper rim
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(red: 0.80, green: 0.88, blue: 0.96))
                    .frame(width: 42, height: 30)
                    .offset(y: -2)

                // Front frosted folder plate
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.96),
                                Color(red: 0.90, green: 0.95, blue: 1.0).opacity(0.92)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 44, height: 28)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color.white, lineWidth: 1)
                    )
                    .shadow(color: Color(red: 0.25, green: 0.45, blue: 0.70).opacity(0.10), radius: 5, y: 2)
            }
            .frame(width: 44, height: 38, alignment: .leading)
        }
    }

    // MARK: - Level 2: 文件夹详情页 (Folder Detail View)

    private func folderDetailView(folder: MemoryFolder) -> some View {
        let docs = store.documents(in: folder.id)

        return VStack(alignment: .leading, spacing: 20) {
            // Top Back Button
            circularIconButton(systemName: "chevron.left") {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                    route = .root
                }
            }

            // Folder Title + Ellipsis Menu
            HStack(alignment: .center) {
                Text(folder.title)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Spacer()

                Menu {
                    Button {
                        composerDefaultFolderID = folder.id
                        isPresentingComposer = true
                    } label: {
                        Label("在此文件夹新建记忆...", systemImage: "plus")
                    }

                    if folder.id == "daily-memories" {
                        Button {
                            Task {
                                await store.regenerateDiary(for: Date())
                                showToast("已更新今日记忆")
                            }
                        } label: {
                            Label("立即归档今日记忆", systemImage: "arrow.clockwise")
                        }
                    } else {
                        Button {
                            _ = store.extractMemoriesFromWorkspace()
                            showToast("已同步最新工作台记忆")
                        } label: {
                            Label("同步最新上下文", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.78))
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.72))
                                .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 0.8))
                                .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.05), radius: 4, y: 2)
                        )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .padding(.top, 4)

            if docs.isEmpty {
                VStack(spacing: 12) {
                    folderIconView(kind: folder.iconKind)
                    Text("暂无记忆文档")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("点击右上角 ••• 可在此文件夹中新建记忆条目")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 64)
                .background(memoryCardSurface(cornerRadius: 22))
            } else {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 14),
                        GridItem(.flexible(), spacing: 14)
                    ],
                    spacing: 14
                ) {
                    ForEach(docs) { doc in
                        documentPreviewCard(document: doc, parentFolder: folder)
                    }
                }
            }
        }
    }

    private func documentPreviewCard(document: MemoryDocument, parentFolder: MemoryFolder) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                route = .document(document, parentFolder: parentFolder)
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(document.title)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                    .lineLimit(1)

                Text(document.updatedLabel)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.mutedText)

                Divider()
                    .overlay(AppSurfaceTheme.sandBorder.opacity(0.45))
                    .padding(.vertical, 4)

                Text(document.cardPreviewSnippet)
                    .font(.system(size: 13.5, weight: .regular, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText.opacity(0.88))
                    .lineSpacing(5.5)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.0),
                                .init(color: .black, location: 0.68),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 248, maxHeight: 248, alignment: .topLeading)
            .background(memoryCardSurface(cornerRadius: 22))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Level 3: 记忆文档阅读页 (Document Detail View)

    private func documentDetailView(document: MemoryDocument, parentFolder: MemoryFolder?) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            // Top Back Button
            circularIconButton(systemName: "chevron.left") {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                    if let parentFolder {
                        route = .folder(parentFolder)
                    } else {
                        route = .root
                    }
                }
            }

            // Document Title + Ellipsis Menu
            HStack(alignment: .center) {
                Text(document.title)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Spacer()

                Menu {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(document.cardPreviewSnippet, forType: .string)
                        showToast("已复制记忆内容")
                    } label: {
                        Label("复制全文内容", systemImage: "doc.on.doc")
                    }

                    if !document.id.hasPrefix("daily-") && document.id != "portrait-xia-kaiyang" {
                        Divider()
                        Button(role: .destructive) {
                            store.deleteDocument(id: document.id)
                            withAnimation {
                                if let parentFolder {
                                    route = .folder(parentFolder)
                                } else {
                                    route = .root
                                }
                            }
                            showToast("已删除该记忆文档")
                        } label: {
                            Label("删除此记忆", systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.78))
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.72))
                                .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 0.8))
                                .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.05), radius: 4, y: 2)
                        )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .padding(.top, 4)

            // Full Structured Document Card
            VStack(alignment: .leading, spacing: 26) {
                ForEach(document.sections) { section in
                    VStack(alignment: .leading, spacing: 14) {
                        if !section.heading.isEmpty {
                            Text(section.heading)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                        }

                        if !section.paragraphs.isEmpty {
                            VStack(alignment: .leading, spacing: 14) {
                                ForEach(Array(section.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                                    Text(paragraph)
                                        .font(.system(size: 14, weight: .regular, design: .rounded))
                                        .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.88))
                                        .lineSpacing(6.5)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }

                        if !section.bullets.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                ForEach(section.bullets) { bullet in
                                    bulletRow(bullet: bullet, document: document)
                                }
                            }
                        }
                    }
                }
            }
            .padding(26)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(memoryCardSurface(cornerRadius: 22))

            // Footer Caption: "此内容由 Today 创建。"
            Text("此内容由 \(document.authorName) 创建。")
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.mutedText)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 6)
        }
    }

    private func bulletRow(bullet: MemoryBulletItem, document: MemoryDocument) -> some View {
        let isHiddenExpired = bullet.isHiddenFromAIContext()
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("•")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(AppSurfaceTheme.primaryText.opacity(isHiddenExpired ? 0.45 : 0.85))

            VStack(alignment: .leading, spacing: 4) {
                if bullet.lead.isEmpty {
                    Text(bullet.detail)
                        .font(.system(size: 13.8, weight: .regular, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText.opacity(isHiddenExpired ? 0.52 : 0.86))
                        .lineSpacing(5.5)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    (
                        Text(bullet.lead)
                            .font(.system(size: 13.8, weight: .bold, design: .rounded))
                            .foregroundColor(AppSurfaceTheme.primaryText.opacity(isHiddenExpired ? 0.55 : 1.0))
                        +
                        Text("：\(bullet.detail)")
                            .font(.system(size: 13.8, weight: .regular, design: .rounded))
                            .foregroundColor(AppSurfaceTheme.primaryText.opacity(isHiddenExpired ? 0.52 : 0.86))
                    )
                    .lineSpacing(5.5)
                    .fixedSize(horizontal: false, vertical: true)
                }

                if bullet.editedByHuman || isHiddenExpired {
                    HStack(spacing: 8) {
                        if bullet.editedByHuman {
                            Text("人工锁定 · AI 不可覆写")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(red: 0.05, green: 0.62, blue: 0.58))
                        }
                        if isHiddenExpired {
                            Text("已过 30 天复核期（对模型隐藏）")
                                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                .foregroundStyle(.orange)
                            Button("续期 30 天") {
                                store.renewDocumentBullet(documentID: document.id, bulletID: bullet.id)
                                showToast("已续期 30 天，恢复对模型可见")
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }

            Spacer(minLength: 8)

            if !document.id.hasPrefix("daily-") && document.id != "portrait-xia-kaiyang" {
                Menu {
                    if isHiddenExpired {
                        Button {
                            store.renewDocumentBullet(documentID: document.id, bulletID: bullet.id)
                            showToast("已续期 30 天")
                        } label: {
                            Label("续期 30 天（恢复模型可见）", systemImage: "arrow.clockwise")
                        }
                    }
                    Button {
                        store.updateDocumentBullet(
                            documentID: document.id,
                            bulletID: bullet.id,
                            newLead: bullet.lead,
                            newDetail: bullet.detail
                        )
                        showToast("已锁定为人工版本，AI 将不再覆盖")
                    } label: {
                        Label("锁定为人工主导（禁止 AI 覆写）", systemImage: "lock.shield")
                    }
                    Divider()
                    Button(role: .destructive) {
                        store.deleteDocumentBullet(documentID: document.id, bulletID: bullet.id)
                        showToast("已撤回条目并防止 AI 重复提议")
                    } label: {
                        Label("撤回此条并防再提", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppSurfaceTheme.mutedText)
                        .padding(6)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
    }
}

// MARK: - 新建记忆文档弹窗

private struct NewMemoryDocumentSheet: View {
    @Environment(\.dismiss) private var dismiss

    let folders: [MemoryFolder]
    let initialFolderID: String
    let onSave: (_ folderID: String, _ title: String, _ sectionHeading: String, _ contentText: String, _ sourceTag: String) -> Void

    @State private var selectedFolderID: String
    @State private var title: String = ""
    @State private var sectionHeading: String = ""
    @State private var contentText: String = ""
    @State private var sourceTag: String = "Device"

    init(
        folders: [MemoryFolder],
        initialFolderID: String,
        onSave: @escaping (_ folderID: String, _ title: String, _ sectionHeading: String, _ contentText: String, _ sourceTag: String) -> Void
    ) {
        self.folders = folders
        self.initialFolderID = initialFolderID
        self.onSave = onSave
        _selectedFolderID = State(initialValue: initialFolderID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("新增记忆文档")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(AppSurfaceTheme.mutedText)
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("所属文件夹")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                Picker("所属文件夹", selection: $selectedFolderID) {
                    ForEach(folders) { folder in
                        Text(folder.title).tag(folder.id)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("文档标题（如：ai-tools-ecosystem 或 research-notes）")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                TextField("输入记忆文档标题...", text: $title)
                    .textFieldStyle(.roundedBorder)
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("分节标题")
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                    TextField("如：核心工具与偏好", text: $sectionHeading)
                        .textFieldStyle(.roundedBorder)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("来源标识")
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                    TextField("如：Gmail / Device", text: $sourceTag)
                        .textFieldStyle(.roundedBorder)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("记忆条目内容（每行一条，支持「名称：描述」自动加粗）")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                TextEditor(text: $contentText)
                    .font(.system(size: 13, design: .rounded))
                    .frame(height: 120)
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(AppSurfaceTheme.sandBorder, lineWidth: 1)
                    )
            }

            HStack {
                Spacer()
                Button("取消") {
                    dismiss()
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppSurfaceTheme.secondaryText)
                .padding(.trailing, 12)

                Button {
                    let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    let cleanContent = contentText.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanTitle.isEmpty, !cleanContent.isEmpty else { return }
                    onSave(selectedFolderID, cleanTitle, sectionHeading, cleanContent, sourceTag)
                    dismiss()
                } label: {
                    Text("保存记忆")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.invertedText)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(AppSurfaceTheme.coralGradient)
                        )
                }
                .buttonStyle(.plain)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || contentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 480)
        .background(AppSurfaceTheme.sandRaised)
    }
}

// MARK: - 记忆版本与审查控制面板 (nanobot / dream-log / dream-restore 启发)

public enum MemoryAuditTab: String, CaseIterable, Hashable {
    case revisions = "版本快照与回滚"
    case pendingReviews = "待审查提案"
}

struct MemoryRevisionAuditSheet: View {
    @ObservedObject var store: ExamMemoryStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: MemoryAuditTab = .revisions
    @State private var selectedRevisionID: String? = nil
    @State private var showRollbackConfirmAlert: Bool = false
    @State private var targetRollbackRevision: MemoryMutationRevision? = nil

    let onRollbackSuccess: (String) -> Void

    init(
        store: ExamMemoryStore = ExamMemoryStore.shared,
        initialTab: MemoryAuditTab = .revisions,
        onRollbackSuccess: @escaping (String) -> Void
    ) {
        self.store = store
        _selectedTab = State(initialValue: initialTab)
        self.onRollbackSuccess = onRollbackSuccess
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            Divider()
                .overlay(AppSurfaceTheme.sandBorder.opacity(0.6))

            tabSelector
                .padding(.horizontal, 20)
                .padding(.vertical, 12)

            Group {
                switch selectedTab {
                case .revisions:
                    revisionsListView
                case .pendingReviews:
                    pendingReviewsListView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 640, minHeight: 520)
        .background(AppSurfaceTheme.sandRaised)
        .alert("确认回滚至该版本？", isPresented: $showRollbackConfirmAlert, presenting: targetRollbackRevision) { rev in
            Button("取消", role: .cancel) {}
            Button("确认回滚", role: .destructive) {
                if store.rollbackToRevision(id: rev.revisionId) {
                    onRollbackSuccess(rev.revisionId)
                    dismiss()
                }
            }
        } message: { rev in
            let diff = store.diff(for: rev)
            Text("将恢复至版本「\(rev.revisionId)」的快照状态。\n变更预估：\(diff.formattedSummary)\n回滚操作亦会记录至可审计事件流中。")
        }
    }

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("记忆版本审查与回滚")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Text("透明追溯 AI 自主演化轨迹，支持差异比对与一键无损撤销")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(AppSurfaceTheme.secondaryText.opacity(0.8))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var tabSelector: some View {
        AppSegmentedControl(
            options: MemoryAuditTab.allCases,
            selection: $selectedTab,
            tint: AppControlPalette.segmentSelected,
            fontSize: 13,
            verticalPadding: 7,
            itemCornerRadius: 10,
            itemSpacing: 6,
            containerPadding: 4,
            containerCornerRadius: 14
        ) { tab in
            if tab == .pendingReviews && !store.pendingMemoryReviews.isEmpty {
                return "\(tab.rawValue) (\(store.pendingMemoryReviews.count))"
            }
            return tab.rawValue
        }
    }

    // MARK: - Revisions Tab (Dream / Revision Diff & Rollback)

    private var revisionsListView: some View {
        Group {
            if store.mutationRevisions.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 36))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    Text("暂无历史版本快照")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                    Text("当 AI 产生记忆沉淀、睡眠学习归纳或状态同步时，将自动记录带 Diff 的版本快照。")
                        .font(.system(size: 12.5, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 360)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(store.mutationRevisions) { rev in
                            revisionRow(rev)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    private func revisionRow(_ rev: MemoryMutationRevision) -> some View {
        let diff = store.diff(for: rev)
        let isExpanded = selectedRevisionID == rev.revisionId

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                // Operation Tag
                Text(rev.operation)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(AppControlPalette.infoText)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(AppControlPalette.info.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                Text(rev.summary)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(rev.timestamp.formatted(date: .numeric, time: .shortened))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)

                Button {
                    targetRollbackRevision = rev
                    showRollbackConfirmAlert = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .bold))
                        Text("回滚")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        Capsule().fill(AppSurfaceTheme.sandBorder.opacity(0.45))
                    )
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                }
                .buttonStyle(.plain)
            }

            // Diff Summary
            HStack(spacing: 8) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                Text(diff.formattedSummary)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                Spacer()

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        if selectedRevisionID == rev.revisionId {
                            selectedRevisionID = nil
                        } else {
                            selectedRevisionID = rev.revisionId
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(isExpanded ? "收起差异" : "详细 Diff")
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(AppSurfaceTheme.coralText)
                }
                .buttonStyle(.plain)
            }

            if isExpanded {
                Divider()
                    .overlay(AppSurfaceTheme.sandBorder.opacity(0.4))
                    .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 6) {
                    if !diff.addedDocumentTitles.isEmpty {
                        diffLine(prefix: "+ 回滚恢复文档: ", items: diff.addedDocumentTitles, color: Color(red: 0.22, green: 0.58, blue: 0.38))
                    }
                    if !diff.modifiedDocumentTitles.isEmpty {
                        diffLine(prefix: "~ 变更文档: ", items: diff.modifiedDocumentTitles, color: Color(red: 0.85, green: 0.52, blue: 0.22))
                    }
                    if !diff.removedDocumentTitles.isEmpty {
                        diffLine(prefix: "- 回滚移除文档: ", items: diff.removedDocumentTitles, color: Color(red: 0.82, green: 0.30, blue: 0.28))
                    }
                    if !diff.lifecycleChanges.isEmpty {
                        diffLine(prefix: "• 状态变动: ", items: diff.lifecycleChanges, color: AppSurfaceTheme.secondaryText)
                    }
                    if diff.isPortraitModified {
                        Text("• 用户画像描述在本次变动中有调整")
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.85))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(AppSurfaceTheme.sandBorder.opacity(0.55), lineWidth: 1)
                )
        )
    }

    private func diffLine(prefix: String, items: [String], color: Color) -> some View {
        HStack(alignment: .top, spacing: 4) {
            Text(prefix)
                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                .foregroundStyle(color)
            Text(items.joined(separator: "、"))
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText.opacity(0.85))
        }
    }

    // MARK: - Pending Reviews Tab (Proposer-Reviewer Human-in-the-loop)

    private var pendingReviewsListView: some View {
        Group {
            if store.pendingMemoryReviews.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(Color(red: 0.28, green: 0.65, blue: 0.42))
                    Text("当前没有待审查的冲突提案")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                    Text("所有来自 AI 的记忆写入均已通过审核门禁或未命中冲突规则。")
                        .font(.system(size: 12.5, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 360)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(store.pendingMemoryReviews) { item in
                            pendingReviewRow(item)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    private func pendingReviewRow(_ item: PendingMemoryReviewItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color(red: 0.88, green: 0.52, blue: 0.18))

                Text("《\(item.documentTitle)》· \(item.lead)")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Spacer()

                Text(item.createdAt.formatted(date: .numeric, time: .shortened))
                    .font(.system(size: 11.5, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)
            }

            Text("拦截原因：\(item.reviewReason)")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)

            VStack(alignment: .leading, spacing: 6) {
                if let existing = item.existingDetail, !existing.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("当前库中已有：")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.tertiaryText)
                        Text(existing)
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(AppSurfaceTheme.sandBorder.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("AI 提议写入：")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.22, green: 0.58, blue: 0.38))
                    Text(item.proposedDetail)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(red: 0.22, green: 0.58, blue: 0.38).opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            HStack {
                Text("来源：\(item.source)")
                    .font(.system(size: 11.5, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.tertiaryText)

                Spacer()

                Button {
                    store.rejectPendingMemoryReview(id: item.id)
                } label: {
                    Text("拒绝并拉黑")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().stroke(AppSurfaceTheme.sandBorder, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    _ = store.approvePendingMemoryReview(id: item.id)
                } label: {
                    Text("通过入库")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.invertedText)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(AppSurfaceTheme.coralGradient)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.85))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(AppSurfaceTheme.sandBorder.opacity(0.55), lineWidth: 1)
                )
        )
    }
}
