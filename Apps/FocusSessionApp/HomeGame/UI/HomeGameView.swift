import AppKit
import SwiftUI

struct HomeGameView: View {
    @ObservedObject var viewModel: HomeGameViewModel
    @State private var keyboard = HomeKeyboardInput()

    var body: some View {
        ZStack {
            HomePalette.deepInk.swiftUIColor

            HomeSceneKitView(viewModel: viewModel)
                .accessibilityLabel("\(viewModel.locationTitle)的 3D 光影场景")

            sceneScrims

            // 装修模式下 HUD 让位给装修浮层：两者都贴在窗口上/下沿，
            // 叠在一起会互相透底（半透明面板会漏出下面的按钮），
            // 也会出现两个"完成"按钮。
            if !viewModel.isRoomEditing {
                VStack(spacing: 0) {
                    topHUD
                    Spacer(minLength: 0)
                    bottomHUD
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                .transition(.opacity)
            }

            toastOverlay

            if viewModel.isRoomEditing {
                RoomEditorOverlay(viewModel: viewModel, editor: viewModel.roomEditor)
                    .transition(.opacity)
                    .zIndex(8)
            }

            if viewModel.shouldShowCreator {
                CharacterCreatorView(
                    mode: viewModel.creatorMode,
                    initialAppearance: viewModel.profile.appearance,
                    onConfirm: { viewModel.confirmAppearance($0) },
                    onCancel: { viewModel.cancelAppearanceEditing() }
                )
                .transition(.opacity)
                .zIndex(10)
            }

            if viewModel.isDeskPanelPresented {
                HomeDeskPanel(viewModel: viewModel)
                    .transition(.opacity)
                    .zIndex(11)
            }

            if viewModel.isReflectionPresented {
                HomeReflectionOverlay(viewModel: viewModel)
                    .transition(.opacity)
                    .zIndex(12)
            }
        }
        .clipped()
        .animation(.easeInOut(duration: 0.2), value: viewModel.shouldShowCreator)
        .animation(.easeInOut(duration: 0.18), value: viewModel.isDeskPanelPresented)
        .animation(.easeInOut(duration: 0.18), value: viewModel.isReflectionPresented)
        .onAppear {
            keyboard.onKeyChange = { key, isPressed in
                viewModel.handleKey(key, isPressed: isPressed)
            }
            keyboard.isEnabled = { !viewModel.isPanelPresented }
            keyboard.start()
        }
        .onDisappear {
            keyboard.stop()
            viewModel.releaseAllKeys()
            viewModel.save()
        }
    }

    private var sceneScrims: some View {
        ZStack {
            LinearGradient(
                colors: [HomePalette.deepInk.swiftUIColor.opacity(0.12), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 90)
            .frame(maxHeight: .infinity, alignment: .top)

            LinearGradient(
                colors: [.clear, HomePalette.deepInk.swiftUIColor.opacity(0.15)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 100)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .allowsHitTesting(false)
    }

    private var topHUD: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top) {
                HStack(spacing: 8) {
                    Image(systemName: viewModel.locationSymbol)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(HomePalette.lamp.swiftUIColor)

                    Text(viewModel.locationTitle)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(HomePalette.cream.swiftUIColor)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(HUDPillBackground())

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .fill(HomePalette.brass.swiftUIColor)
                        Circle()
                            .stroke(HomePalette.brassDark.swiftUIColor, lineWidth: 1.4)
                            .padding(1.6)
                        Image(systemName: "leaf.fill")
                            .font(.system(size: 6, weight: .black))
                            .foregroundStyle(HomePalette.brassDark.swiftUIColor)
                    }
                    .frame(width: 17, height: 17)

                    Text(viewModel.profile.coins >= 999_999 ? "∞" : "\(viewModel.profile.coins)")
                        .font(.system(size: viewModel.profile.coins >= 999_999 ? 18 : 15, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(HomePalette.cream.swiftUIColor)
                        .contentTransition(.numericText())

                    Text("金币")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.55))
                }
                .padding(.leading, 10)
                .padding(.trailing, 13)
                .padding(.vertical, 7)
                .background(HUDPillBackground())

                if viewModel.pendingCoins > 0 {
                    Button {
                        viewModel.claimAllPendingRewards()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 8, weight: .bold))
                            Text("奖励 +\(viewModel.pendingCoins) · 领取")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .monospacedDigit()
                        }
                        .foregroundStyle(HomePalette.ink.swiftUIColor)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(HomePalette.lamp.swiftUIColor)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            }

            focusStatusBar
        }
    }

    @ViewBuilder
    private var focusStatusBar: some View {
        if viewModel.isFocusActive {
            HStack(spacing: 8) {
                Image(systemName: viewModel.isFocusPaused ? "pause.fill" : "leaf.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(HomePalette.lamp.swiftUIColor)

                Text(viewModel.isFocusPaused ? "已暂停" : "专注中")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.72))

                Text(viewModel.focusRemainingText)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(HomePalette.cream.swiftUIColor)

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(HomePalette.cream.swiftUIColor.opacity(0.14))
                        Capsule()
                            .fill(HomePalette.brass.swiftUIColor)
                            .frame(width: max(0, geometry.size.width * viewModel.focusProgress))
                    }
                }
                .frame(width: 74, height: 4)

                focusActionButton(
                    symbol: viewModel.isFocusPaused ? "play.fill" : "pause.fill",
                    label: viewModel.isFocusPaused ? "继续" : "暂停"
                ) {
                    viewModel.pauseOrResumeFocus()
                }

                focusActionButton(symbol: "checkmark", label: "结束") {
                    viewModel.finishFocusNow()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(HUDPillBackground())
            .transition(.opacity.combined(with: .move(edge: .top)))
        } else if viewModel.needsReflection && !viewModel.isReflectionPresented {
            Button {
                viewModel.reopenReflectionPanel()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(HomePalette.lamp.swiftUIColor)
                    Text("专注结束 · 去结算")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(HomePalette.cream.swiftUIColor)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.4))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(HUDPillBackground())
            }
            .buttonStyle(.plain)
        }
    }

    private func focusActionButton(
        symbol: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 8, weight: .bold))
                Text(label)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(HomePalette.ink.swiftUIColor)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(
                Capsule(style: .continuous)
                    .fill(HomePalette.cream.swiftUIColor.opacity(0.88))
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var bottomHUD: some View {
        VStack(spacing: 8) {
            if !viewModel.isFocusActive,
               !viewModel.isSeatedAtDesk,
               !viewModel.isReflectionPresented,
               let hint = viewModel.onboardingHint {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(HomePalette.lamp.swiftUIColor)

                    Text(hint)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.72))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(HUDPillBackground())
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let interaction = viewModel.interaction,
               !viewModel.isFocusActive,
               !viewModel.isSeatedAtDesk {
                HStack(spacing: 8) {
                    Image(systemName: interaction.symbolName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(HomePalette.lamp.swiftUIColor)

                    Text(interaction.prompt)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(HomePalette.cream.swiftUIColor)

                    keyCap("E")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(HUDPillBackground())
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    HStack(spacing: 2) {
                        keyCap("W")
                        keyCap("A")
                        keyCap("S")
                        keyCap("D")
                    }

                    Text("走动")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.68))

                    Rectangle()
                        .fill(HomePalette.cream.swiftUIColor.opacity(0.14))
                        .frame(width: 1, height: 13)
                        .padding(.horizontal, 2)

                    keyCap("E")

                    Text("互动")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.68))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(HUDPillBackground())

                Spacer()

                HStack(spacing: 8) {
                    if viewModel.scene == .room, viewModel.profile.hasCreatedCharacter {
                        Button {
                            viewModel.toggleRoomEditing()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: viewModel.isRoomEditing ? "checkmark.circle.fill" : "slider.horizontal.3")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(HomePalette.lamp.swiftUIColor)

                                Text(viewModel.isRoomEditing ? "完成" : "装修")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.88))
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(HUDPillBackground())
                        }
                        .buttonStyle(.plain)
                    }

                    if !viewModel.isRoomEditing {
                        Button {
                            viewModel.toggleFirstPersonCamera()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: viewModel.isFirstPersonActive ? "person.fill.viewfinder" : "cube.transparent")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(HomePalette.lamp.swiftUIColor)

                                Text(viewModel.isFirstPersonActive ? "第一人称" : "等距视角")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.88))
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(HUDPillBackground())
                        }
                        .buttonStyle(.plain)
                        .help(viewModel.isFirstPersonActive ? "角色第一人称视角（W/S 前后移动，A/D 旋转视角，按住鼠标拖拽环顾）" : "切换为角色第一人称视角")
                    }

                    Button {
                        viewModel.toggleDayNight()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: viewModel.timeOfDaySymbol)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(HomePalette.lamp.swiftUIColor)

                            Text(viewModel.timeOfDayLabel)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.78))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(HUDPillBackground())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.84), value: viewModel.interaction)
    }

    private var toastOverlay: some View {
        VStack {
            Spacer()

            if let toast = viewModel.toast {
                Text(toast)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(HomePalette.ink.swiftUIColor)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        Capsule(style: .continuous)
                            .fill(HomePalette.cream.swiftUIColor)
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(HomePalette.creamShade.swiftUIColor, lineWidth: 1)
                            )
                            .shadow(color: HomePalette.deepInk.swiftUIColor.opacity(0.35), radius: 10, y: 4)
                    )
                    .padding(.bottom, 108)
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.22), value: viewModel.toast)
    }

    private func keyCap(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(HomePalette.ink.swiftUIColor.opacity(0.86))
            .frame(width: 19, height: 19)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(HomePalette.cream.swiftUIColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(HomePalette.woodDark.swiftUIColor.opacity(0.28), lineWidth: 1)
                    )
            )
    }
}

private struct HUDPillBackground: View {
    var body: some View {
        Capsule(style: .continuous)
            .fill(HomePalette.ink.swiftUIColor.opacity(0.66))
            .overlay(
                Capsule(style: .continuous)
                    .stroke(HomePalette.cream.swiftUIColor.opacity(0.13), lineWidth: 1)
            )
            .shadow(color: HomePalette.deepInk.swiftUIColor.opacity(0.30), radius: 8, y: 3)
    }
}

extension PixelColor {
    var swiftUIColor: Color {
        Color(
            .sRGB,
            red: Double(red) / 255,
            green: Double(green) / 255,
            blue: Double(blue) / 255,
            opacity: Double(alpha) / 255
        )
    }
}
