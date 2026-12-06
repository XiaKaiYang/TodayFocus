import SwiftUI

struct WhiteNoiseDashboardView: View {
    @ObservedObject var viewModel: WhiteNoiseViewModel

    var body: some View {
        ZStack {
            AppCanvasBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 1. 顶部紧凑背景音总开关 (Background sound)
                    backgroundSoundBanner

                    // 2. 专注与休息音频配置（等高双列网格 / ViewThatFits）
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 16) {
                            focusAudioCard
                            breakAudioCard
                        }
                        .fixedSize(horizontal: false, vertical: true)

                        VStack(alignment: .leading, spacing: 16) {
                            focusAudioCard
                            breakAudioCard
                        }
                    }
                }
                .padding(24)
            }
        }
        .onDisappear {
            viewModel.stopPreview()
        }
    }

    // MARK: - 背景音总开关横幅 (Background sound)

    private var backgroundSoundBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 24))
                .foregroundStyle(AppSurfaceTheme.deepTeal)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("专注背景声音开关 (Background sound)")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text(viewModel.preferences.backgroundSoundEnabled ? "已启用" : "已静音")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule()
                                .fill(viewModel.preferences.backgroundSoundEnabled ? Color.green.opacity(0.16) : Color.gray.opacity(0.14))
                        )
                        .foregroundStyle(viewModel.preferences.backgroundSoundEnabled ? Color.green : AppSurfaceTheme.secondaryText)
                }

                Text("开启后随专注与休息周期自动播放。推荐尝试 Clock Ticking、Ocean Waves 或 Gong 等声音。")
                    .font(.system(size: 12))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
            }

            Spacer(minLength: 12)

            Toggle(
                "",
                isOn: Binding(
                    get: { viewModel.preferences.backgroundSoundEnabled },
                    set: { viewModel.setBackgroundSoundEnabled($0) }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .tint(AppSurfaceTheme.coralClay)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    // MARK: - 专注时段音频卡片 (Focus Session Audio)

    private var focusAudioCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "target")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AppSurfaceTheme.coralClay)
                Text("专注时段声音")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
            }

            // 1. 专注背景音 (Session sound)
            CompactSoundRow(
                iconName: "waveform",
                title: "专注背景音 (Session sound)",
                selectedTitle: viewModel.displayTitle(for: viewModel.preferences.sessionSoundName),
                options: viewModel.sessionSoundOptions,
                volume: viewModel.preferences.sessionSoundVolume,
                isPreviewing: viewModel.isCardPreviewing("sessionSound"),
                onVolumeChange: { viewModel.updateSessionSoundVolume($0) },
                onSelect: { viewModel.updateSessionSoundName($0) },
                onTogglePreview: {
                    viewModel.togglePreview(
                        cardKey: "sessionSound",
                        assetName: viewModel.preferences.sessionSoundName,
                        volume: viewModel.preferences.sessionSoundVolume,
                        isLoop: true
                    )
                }
            )

            // 2. 专注完成提示音 (Session end sound)
            CompactSoundRow(
                iconName: "bell.badge",
                title: "专注结束音 (Session end sound)",
                selectedTitle: viewModel.displayTitle(for: viewModel.preferences.sessionEndSoundName),
                options: viewModel.sessionEndSoundOptions,
                volume: viewModel.preferences.sessionEndSoundVolume,
                isPreviewing: viewModel.isCardPreviewing("sessionEndSound"),
                onVolumeChange: { viewModel.updateSessionEndSoundVolume($0) },
                onSelect: { viewModel.updateSessionEndSoundName($0) },
                onTogglePreview: {
                    viewModel.togglePreview(
                        cardKey: "sessionEndSound",
                        assetName: viewModel.preferences.sessionEndSoundName,
                        volume: viewModel.preferences.sessionEndSoundVolume,
                        isLoop: false
                    )
                }
            )

            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }

    // MARK: - 休息时段音频卡片 (Break Audio)

    private var breakAudioCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "cup.and.saucer.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AppSurfaceTheme.deepTeal)
                Text("休息时段声音")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
            }

            // 1. 休息背景音 (Break sound)
            CompactSoundRow(
                iconName: "leaf",
                title: "休息背景音 (Break sound)",
                selectedTitle: viewModel.displayTitle(for: viewModel.preferences.breakSoundName),
                options: viewModel.breakSoundOptions,
                volume: viewModel.preferences.breakSoundVolume,
                isPreviewing: viewModel.isCardPreviewing("breakSound"),
                onVolumeChange: { viewModel.updateBreakSoundVolume($0) },
                onSelect: { viewModel.updateBreakSoundName($0) },
                onTogglePreview: {
                    viewModel.togglePreview(
                        cardKey: "breakSound",
                        assetName: viewModel.preferences.breakSoundName,
                        volume: viewModel.preferences.breakSoundVolume,
                        isLoop: true
                    )
                }
            )

            // 2. 休息结束提示音 (Break end sound)
            CompactSoundRow(
                iconName: "alarm",
                title: "休息结束音 (Break end sound)",
                selectedTitle: viewModel.displayTitle(for: viewModel.preferences.breakEndSoundName),
                options: viewModel.breakEndSoundOptions,
                volume: viewModel.preferences.breakEndSoundVolume,
                isPreviewing: viewModel.isCardPreviewing("breakEndSound"),
                onVolumeChange: { viewModel.updateBreakEndSoundVolume($0) },
                onSelect: { viewModel.updateBreakEndSoundName($0) },
                onTogglePreview: {
                    viewModel.togglePreview(
                        cardKey: "breakEndSound",
                        assetName: viewModel.preferences.breakEndSoundName,
                        volume: viewModel.preferences.breakEndSoundVolume,
                        isLoop: false
                    )
                }
            )

            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AppCardSurface(style: .standard, cornerRadius: 22))
    }
}

// MARK: - 紧凑型音频设置行组件 (CompactSoundRow)

private struct CompactSoundRow: View {
    let iconName: String
    let title: String
    let selectedTitle: String
    let options: [AppDropdownOption<String>]
    let volume: Double
    let isPreviewing: Bool
    let onVolumeChange: (Double) -> Void
    let onSelect: (String) -> Void
    let onTogglePreview: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header Row: Icon, Title, Audition Button, Dropdown Selector
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: iconName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppSurfaceTheme.deepTeal)
                    Text(title)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                // 试听 / 停止按钮
                Button(action: onTogglePreview) {
                    HStack(spacing: 2) {
                        Image(systemName: isPreviewing ? "stop.fill" : "play.fill")
                            .font(.system(size: 8, weight: .bold))
                        Text(isPreviewing ? "停止" : "试听")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule()
                            .fill(isPreviewing ? Color.accentColor : Color.black.opacity(0.04))
                    )
                    .overlay(
                        Capsule()
                            .stroke(isPreviewing ? Color.clear : Color.black.opacity(0.09), lineWidth: 0.8)
                    )
                    .foregroundStyle(isPreviewing ? AppSurfaceTheme.invertedText : AppSurfaceTheme.primaryText)
                }
                .buttonStyle(.plain)
                .help(isPreviewing ? "停止试听" : "试听当前声音")

                // 声音下拉选择器
                Menu {
                    ForEach(options, id: \.value) { option in
                        Button(option.title) {
                            onSelect(option.value)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(selectedTitle)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                            .lineLimit(1)

                        Spacer()

                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.white.opacity(0.96))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color.black.opacity(0.11), lineWidth: 0.8)
                    )
                }
                .menuStyle(.borderlessButton)
                .frame(width: 145)
            }

            // Volume Slider Row: 音量调节 (Volume)
            HStack(spacing: 6) {
                Text("音量 Volume")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .frame(width: 68, alignment: .leading)

                Image(systemName: "speaker.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                Slider(
                    value: Binding(
                        get: { volume },
                        set: { onVolumeChange($0) }
                    ),
                    in: 0...1
                )
                .tint(AppControlPalette.sliderAccent)

                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                Text("\(Int(volume * 100))%")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .frame(width: 28, alignment: .trailing)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black.opacity(0.02))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.black.opacity(0.05), lineWidth: 0.8)
                )
        )
    }
}
