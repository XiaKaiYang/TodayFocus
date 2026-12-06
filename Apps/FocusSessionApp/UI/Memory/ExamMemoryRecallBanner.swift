import SwiftUI
import FocusSessionCore

/// 专注备考时段前的记忆唤醒横幅（根据当前任务与艾宾浩斯曲线自动推荐待复习薄弱点）
public struct ExamMemoryRecallBanner: View {
    @ObservedObject private var store = ExamMemoryStore.shared
    public let currentTaskTitle: String?
    @State private var isExpanded = false
    @State private var dismissedMemoryIDs: Set<UUID> = []

    public init(currentTaskTitle: String? = nil) {
        self.currentTaskTitle = currentTaskTitle
    }

    private var activeDueMemory: ExamMemoryItem? {
        let due = store.dueMemories().filter { !dismissedMemoryIDs.contains($0.id) }
        // 优先匹配当前任务相关的考点
        if let title = currentTaskTitle, !title.isEmpty {
            if let matched = due.first(where: { title.localizedCaseInsensitiveContains($0.subject) || title.localizedCaseInsensitiveContains($0.topic) }) {
                return matched
            }
        }
        return due.first
    }

    private let warmSage = Color(red: 0.34, green: 0.56, blue: 0.45)

    public var body: some View {
        if let memory = activeDueMemory {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 12))
                        .foregroundStyle(AppSurfaceTheme.coralClay)

                    Text("AI 长期记忆上下文")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.coralClay)

                    Text("·")
                        .foregroundStyle(AppSurfaceTheme.tertiaryText)

                    Text("【\(memory.subject)】\(memory.topic)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                        .lineLimit(1)

                    Spacer()

                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                            isExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(isExpanded ? "收起" : "查看详情")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundStyle(AppSurfaceTheme.coralClay)
                    }
                    .buttonStyle(.plain)

                    Button {
                        withAnimation {
                            _ = dismissedMemoryIDs.insert(memory.id)
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(AppSurfaceTheme.tertiaryText)
                    }
                    .buttonStyle(.plain)
                    .help("隐藏提示")
                }

                if isExpanded {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 6) {
                            Text("•")
                                .font(.system(size: 13, weight: .black))
                                .foregroundStyle(warmSage)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("长期上下文认知")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(warmSage)
                                Text(memory.coreConcept)
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.primaryText)
                            }
                        }

                        HStack(alignment: .top, spacing: 6) {
                            Text("•")
                                .font(.system(size: 13, weight: .black))
                                .foregroundStyle(AppSurfaceTheme.coralClay)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("感知来源与关联链路")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.coralClay)
                                Text(memory.trapAndMistake)
                                    .font(.system(size: 12, weight: .regular, design: .rounded))
                                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                            }
                        }
                    }
                    .padding(.top, 4)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppSurfaceTheme.sandBase.opacity(0.68))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(AppSurfaceTheme.coralClay.opacity(0.24), lineWidth: 1)
                    )
                    .shadow(color: AppSurfaceTheme.darkShadow.opacity(0.06), radius: 4, y: 2)
            )
        }
    }
}
