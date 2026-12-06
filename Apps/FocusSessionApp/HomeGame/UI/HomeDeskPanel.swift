import SwiftUI

struct HomeDeskPanel: View {
    @ObservedObject var viewModel: HomeGameViewModel

    private let durationChoices = [15, 25, 45, 60]

    var body: some View {
        ZStack {
            HomePalette.deepInk.swiftUIColor.opacity(0.78)
                .ignoresSafeArea()
                .onTapGesture {
                    viewModel.closeDeskPanel()
                }

            VStack(alignment: .leading, spacing: 12) {
                header

                taskSection

                quickTaskRow

                durationRow

                if let error = viewModel.sessionError, !error.isEmpty {
                    Text(error)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(HomePalette.coral.swiftUIColor)
                }

                footer
            }
            .padding(22)
            .frame(width: 520)
            .background(cardBackground)
            .padding(24)
        }
        .transition(.opacity)
        .onExitCommand {
            viewModel.closeDeskPanel()
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(HomePalette.lamp.swiftUIColor.opacity(0.16))
                Image(systemName: "chair.lounge.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(HomePalette.lamp.swiftUIColor)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text("坐下，做一件事")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(HomePalette.cream.swiftUIColor)

                Text("挑一件今天的事，专注一会儿。时长结束就会带回金币。")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.58))
            }

            Spacer(minLength: 0)

            Button {
                viewModel.closeDeskPanel()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.66))
                    .frame(width: 26, height: 26)
                    .background(
                        Circle()
                            .fill(HomePalette.cream.swiftUIColor.opacity(0.07))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭")
        }
    }

    private var taskSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("今天想做的事")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.44))

            if viewModel.focusTaskSelections.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.4))
                    Text("今日没有待办。可以直接在下面写一件开始。")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.56))
                }
                .padding(.horizontal, 12)
                .frame(height: 42)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(HomePalette.cream.swiftUIColor.opacity(0.04))
                )
            } else {
                ScrollView(.vertical) {
                    VStack(spacing: 4) {
                        ForEach(viewModel.focusTaskSelections) { selection in
                            taskRow(selection)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: 176)
            }
        }
    }

    private func taskRow(_ selection: CurrentSessionTaskSelection) -> some View {
        let isSelected = viewModel.session?.selectedTaskSelection == selection
        return Button {
            viewModel.chooseDeskTask(selection)
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(
                            isSelected
                                ? HomePalette.brassDark.swiftUIColor
                                : HomePalette.cream.swiftUIColor.opacity(0.12)
                        )
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .black))
                            .foregroundStyle(HomePalette.ink.swiftUIColor)
                    }
                }
                .frame(width: 16, height: 16)

                Text(selection.selectorTitle)
                    .font(.system(size: 12, weight: isSelected ? .bold : .medium, design: .rounded))
                    .foregroundStyle(
                        isSelected
                            ? HomePalette.ink.swiftUIColor
                            : HomePalette.cream.swiftUIColor.opacity(0.82)
                    )
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(selection.isCountUp ? "正计时" : "\(selection.estimatedMinutes) 分钟")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(
                        isSelected
                            ? HomePalette.ink.swiftUIColor.opacity(0.58)
                            : HomePalette.cream.swiftUIColor.opacity(0.4)
                    )
            }
            .padding(.horizontal, 11)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isSelected
                            ? HomePalette.lamp.swiftUIColor
                            : HomePalette.cream.swiftUIColor.opacity(0.05)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(
                        isSelected
                            ? HomePalette.brass.swiftUIColor.opacity(0.42)
                            : HomePalette.cream.swiftUIColor.opacity(0.08),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(selection.selectorTitle)
    }

    private var quickTaskRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.42))

                TextField("或者直接写一件小事…", text: $viewModel.deskQuickTaskTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(HomePalette.cream.swiftUIColor)
                    .onSubmit {
                        viewModel.createQuickTaskForDesk()
                    }
            }
            .padding(.horizontal, 11)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(HomePalette.cream.swiftUIColor.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(HomePalette.cream.swiftUIColor.opacity(0.1), lineWidth: 1)
            )

            Button {
                viewModel.createQuickTaskForDesk()
            } label: {
                Text("加入")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.82))
                    .padding(.horizontal, 13)
                    .frame(height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(HomePalette.cream.swiftUIColor.opacity(0.08))
                    )
            }
            .buttonStyle(.plain)
            .disabled(viewModel.deskQuickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(viewModel.deskQuickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
        }
    }

    private var durationRow: some View {
        HStack(spacing: 8) {
            Text("专注时长")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.44))
                .frame(width: 58, alignment: .leading)

            ForEach(durationChoices, id: \.self) { minutes in
                let isSelected = viewModel.focusDurationMinutes == minutes
                Button {
                    viewModel.setDeskDuration(minutes)
                } label: {
                    Text("\(minutes) 分钟")
                        .font(.system(size: 11, weight: isSelected ? .bold : .medium, design: .rounded))
                        .foregroundStyle(
                            isSelected
                                ? HomePalette.ink.swiftUIColor
                                : HomePalette.cream.swiftUIColor.opacity(0.72)
                        )
                        .padding(.horizontal, 11)
                        .frame(height: 27)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    isSelected
                                        ? HomePalette.lamp.swiftUIColor
                                        : HomePalette.cream.swiftUIColor.opacity(0.06)
                                )
                        )
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)

            Button {
                viewModel.closeDeskPanel()
            } label: {
                Text("再等等")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.6))
                    .padding(.horizontal, 14)
                    .frame(height: 34)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)

            Button {
                viewModel.startDeskFocus()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text("开始专注")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                }
                .foregroundStyle(HomePalette.deepInk.swiftUIColor)
                .padding(.horizontal, 18)
                .frame(height: 36)
                .background(
                    Capsule(style: .continuous)
                        .fill(HomePalette.coral.swiftUIColor)
                        .shadow(color: HomePalette.coralDark.swiftUIColor.opacity(0.35), radius: 8, y: 3)
                )
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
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
