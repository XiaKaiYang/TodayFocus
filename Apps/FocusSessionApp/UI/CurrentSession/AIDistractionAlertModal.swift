import SwiftUI
import FocusSessionCore

struct AIDistractionAlertModal: View {
    let verdict: FocusVerdict
    let targetGoal: String
    let onDismiss: () -> Void
    let onPauseSession: () -> Void
    var onFalsePositiveFeedback: (() -> Void)? = nil

    private let textPrimary = AppOverlayPalette.textPrimary
    private let textSecondary = AppOverlayPalette.textSecondary
    private let textMuted = AppOverlayPalette.textMuted
    private let alertOrange = AppFeedbackPalette.caution

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture {
                    onDismiss()
                }

            VStack(alignment: .leading, spacing: 16) {
                // Header
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(alertOrange.opacity(0.18))
                            .frame(width: 42, height: 42)

                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(alertOrange)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("专注偏离提醒")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(textPrimary)

                        Text("AI 视觉大模型研判发现当前活动偏离既定目标")
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(textSecondary)
                    }

                    Spacer()

                    Button {
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(textMuted)
                            .padding(6)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }

                // Details Container
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 8) {
                        Text("🎯")
                            .font(.system(size: 13))
                        Text("既定目标：")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(textSecondary)
                        Text(targetGoal.isEmpty ? "保持目标专注" : targetGoal)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(textPrimary)
                    }

                    HStack(alignment: .top, spacing: 8) {
                        Text("⚠️")
                            .font(.system(size: 13))
                        Text("检测活动：")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(textSecondary)
                        Text(verdict.currentActivity)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(alertOrange)
                    }

                    if !verdict.reasoning.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("💡 研判说明：")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(textMuted)
                            Text(verdict.reasoning)
                                .font(.system(size: 12, weight: .regular))
                                .foregroundStyle(textSecondary)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    HStack(spacing: 8) {
                        let timeStr = verdict.timestamp.formatted(date: .omitted, time: .standard)
                        Text("⏱️ 时间：\(timeStr)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(textMuted)

                        Text("·")
                            .foregroundStyle(textMuted)

                        Text("置信度：\(Int(verdict.confidence * 100))%")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(textMuted)
                    }
                    .padding(.top, 2)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.black.opacity(0.28))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.white.opacity(0.08), lineWidth: 1)
                        )
                )

                // Actions
                HStack(spacing: 10) {
                    // Secondary: 暂停本次专注
                    Button {
                        onPauseSession()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "pause.circle")
                                .font(.system(size: 13, weight: .medium))
                            Text("暂停专注")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.white.opacity(0.10))
                        )
                        .foregroundStyle(textPrimary)
                    }
                    .buttonStyle(.plain)

                    // Boundary Set Feedback: 误判纠偏（我在查资料）
                    Button {
                        if let feedback = onFalsePositiveFeedback {
                            feedback()
                        } else {
                            AIVisionCoordinator.shared.recordFalsePositiveCorrection(
                                for: verdict.id,
                                userNote: "用户在弹窗中标记：正常查阅目标相关资料"
                            )
                            onDismiss()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "book.pages")
                                .font(.system(size: 12, weight: .semibold))
                            Text("我在查资料")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.white.opacity(0.14))
                        )
                        .foregroundStyle(textPrimary)
                    }
                    .buttonStyle(.plain)

                    // Primary: 回归目标并继续
                    Button {
                        onDismiss()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 13, weight: .bold))
                            Text("继续专注")
                                .font(.system(size: 13, weight: .bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(AppFeedbackPalette.positive)
                        )
                        .foregroundStyle(AppSurfaceTheme.invertedText)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
            .frame(width: 440)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(AppOverlayPalette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(alertOrange.opacity(0.45), lineWidth: 1.2)
            )
            .shadow(color: Color.black.opacity(0.4), radius: 24, y: 10)
        }
    }
}
