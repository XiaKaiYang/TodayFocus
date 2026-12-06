import FocusSessionCore
import SwiftUI

struct HomeReflectionOverlay: View {
    @ObservedObject var viewModel: HomeGameViewModel

    var body: some View {
        ZStack {
            HomePalette.deepInk.swiftUIColor.opacity(0.8)
                .ignoresSafeArea()
                .onTapGesture {
                    viewModel.dismissReflectionPanel()
                }

            Group {
                if viewModel.needsReflection {
                    reflectionForm
                } else if let reward = viewModel.latestSettlement {
                    rewardCard(reward)
                } else if viewModel.pendingCoins > 0 {
                    pendingRewardCard
                } else {
                    EmptyView()
                }
            }
            .padding(24)
        }
        .transition(.opacity)
        .onExitCommand {
            viewModel.dismissReflectionPanel()
        }
    }

    private var reflectionForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("这一程结束了")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(HomePalette.cream.swiftUIColor)

                if let intention = viewModel.session?.currentIntention, !intention.isEmpty {
                    Text("「\(intention)」")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(HomePalette.lamp.swiftUIColor.opacity(0.8))
                        .lineLimit(2)
                }

                Text("刚才的感觉怎么样？记下来，就能把这段时间换成金币。")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.58))
            }

            HStack(spacing: 8) {
                moodButton(.focused, symbol: "scope", title: "很专注", detail: "心是定的")
                moodButton(.neutral, symbol: "leaf", title: "还平静", detail: "稳稳当当")
                moodButton(.distracted, symbol: "cloud", title: "有点散", detail: "也算完成")
            }

            if let error = viewModel.sessionError, !error.isEmpty {
                Text(error)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(HomePalette.coral.swiftUIColor)
            }

            HStack(spacing: 8) {
                Button {
                    viewModel.dismissReflectionPanel()
                } label: {
                    Text("稍后再说")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.6))
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)

                Spacer(minLength: 0)

                Button {
                    viewModel.submitReflection()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                        Text("记下并收金币")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(HomePalette.deepInk.swiftUIColor)
                    .padding(.horizontal, 17)
                    .frame(height: 36)
                    .background(
                        Capsule(style: .continuous)
                            .fill(HomePalette.coral.swiftUIColor)
                    )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .disabled(viewModel.reflectionMood == nil)
                .opacity(viewModel.reflectionMood == nil ? 0.45 : 1)
            }
        }
        .padding(22)
        .frame(width: 430)
        .background(cardBackground)
    }

    private func moodButton(
        _ mood: SessionReflectionMood,
        symbol: String,
        title: String,
        detail: String
    ) -> some View {
        let isSelected = viewModel.reflectionMood == mood
        return Button {
            viewModel.selectReflectionMood(mood)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(
                        isSelected
                            ? HomePalette.ink.swiftUIColor
                            : HomePalette.cream.swiftUIColor.opacity(0.7)
                    )

                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .bold : .semibold, design: .rounded))

                Text(detail)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .opacity(0.55)
            }
            .foregroundStyle(
                isSelected
                    ? HomePalette.ink.swiftUIColor
                    : HomePalette.cream.swiftUIColor.opacity(0.8)
            )
            .frame(maxWidth: .infinity)
            .frame(height: 84)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        isSelected
                            ? HomePalette.lamp.swiftUIColor
                            : HomePalette.cream.swiftUIColor.opacity(0.05)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        isSelected
                            ? HomePalette.brass.swiftUIColor.opacity(0.4)
                            : HomePalette.cream.swiftUIColor.opacity(0.1),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func rewardCard(_ reward: HomeReward) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                coinMark
                Text("专注换来的")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.62))
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("+\(reward.coins)")
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(HomePalette.lamp.swiftUIColor)

                Text("金币")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.7))
            }

            Text("\(max(1, reward.focusedMinutes)) 分钟专注 · \(reward.intention)")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.55))
                .lineLimit(2)
                .multilineTextAlignment(.center)

            HStack(spacing: 8) {
                Button {
                    viewModel.dismissReflectionPanel()
                } label: {
                    Text("稍后收")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.6))
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.claimSettlement(reward)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "tray.and.arrow.down.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text("收下")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(HomePalette.deepInk.swiftUIColor)
                    .padding(.horizontal, 20)
                    .frame(height: 36)
                    .background(
                        Capsule(style: .continuous)
                            .fill(HomePalette.lamp.swiftUIColor)
                    )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 330)
        .background(cardBackground)
    }

    private var pendingRewardCard: some View {
        VStack(spacing: 12) {
            coinMark

            Text("还有 \(viewModel.pendingCoins) 枚金币没收")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(HomePalette.cream.swiftUIColor)

            Text("这些是之前专注换来的，收下就会放进钱袋。")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.56))

            HStack(spacing: 8) {
                Button {
                    viewModel.dismissReflectionPanel()
                } label: {
                    Text("稍后")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.6))
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.claimAllPendingRewards()
                } label: {
                    Text("全部收下")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(HomePalette.deepInk.swiftUIColor)
                        .padding(.horizontal, 20)
                        .frame(height: 36)
                        .background(
                            Capsule(style: .continuous)
                                .fill(HomePalette.lamp.swiftUIColor)
                        )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 330)
        .background(cardBackground)
    }

    private var coinMark: some View {
        ZStack {
            Circle()
                .fill(HomePalette.brass.swiftUIColor)
                .frame(width: 30, height: 30)
            Circle()
                .stroke(HomePalette.brassDark.swiftUIColor, lineWidth: 1.6)
                .frame(width: 27, height: 27)
            Image(systemName: "leaf.fill")
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(HomePalette.brassDark.swiftUIColor)
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [HomePalette.ink.swiftUIColor, HomePalette.deepInk.swiftUIColor],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(HomePalette.cream.swiftUIColor.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: HomePalette.deepInk.swiftUIColor.opacity(0.5), radius: 26, y: 12)
    }
}
