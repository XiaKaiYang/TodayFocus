import AppKit
import SwiftUI

/// 装修模式的浮层。
///
/// 它只发意图，不改数据：所有改动都经过 `RoomEditor` 的命令栈，
/// 所以"点按钮"和"拖家具"在撤销栈里是同一种东西。
struct RoomEditorOverlay: View {
    @ObservedObject var viewModel: HomeGameViewModel
    @ObservedObject var editor: RoomEditor

    /// 家具库展开状态。进入装修默认直接打开家具库。
    @State private var isLibraryOpen = true

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0)
                bottomPanel
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            if isLibraryOpen {
                RoomFurnitureLibrary(viewModel: viewModel, editor: editor) {
                    withAnimation(.easeOut(duration: 0.16)) { isLibraryOpen = false }
                }
                .frame(width: 306)
                .padding(.leading, 16)
                .padding(.top, 54)
                .padding(.bottom, 64)
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
    }

    // MARK: - 顶部提示

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "hand.draw.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(HomePalette.lamp.swiftUIColor)
                Text(editor.issue?.message ?? "拖动家具调整位置 · 每次转 45°")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(
                        editor.issue == nil
                            ? HomePalette.cream.swiftUIColor.opacity(0.82)
                            : Color(red: 0.98, green: 0.55, blue: 0.50)
                    )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule(style: .continuous)
                    .fill(HomePalette.deepInk.swiftUIColor.opacity(0.72))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(HomePalette.cream.swiftUIColor.opacity(0.10), lineWidth: 1)
            )

            Spacer(minLength: 0)

            Button {
                withAnimation(.easeOut(duration: 0.16)) { isLibraryOpen.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isLibraryOpen ? "chevron.left" : "square.grid.2x2.fill")
                        .font(.system(size: 9, weight: .bold))
                    Text(isLibraryOpen ? "收起家具库" : "家具库 \(RoomFurnitureLibrary.allRecords.count)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(
                    isLibraryOpen
                        ? HomePalette.deepInk.swiftUIColor
                        : HomePalette.cream.swiftUIColor.opacity(0.88)
                )
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            isLibraryOpen
                                ? HomePalette.lamp.swiftUIColor.opacity(0.9)
                                : HomePalette.deepInk.swiftUIColor.opacity(0.72)
                        )
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(HomePalette.cream.swiftUIColor.opacity(isLibraryOpen ? 0 : 0.10), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            Button {
                viewModel.toggleRoomEditing()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                    Text("完成")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(HomePalette.deepInk.swiftUIColor)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule(style: .continuous)
                        .fill(HomePalette.lamp.swiftUIColor)
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 底部面板

    private var bottomPanel: some View {
        actionRow
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(HomePalette.deepInk.swiftUIColor.opacity(0.96))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(HomePalette.cream.swiftUIColor.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.35), radius: 16, y: 6)
    }

    private var actionRow: some View {
        HStack(spacing: 8) {
            iconButton(symbol: "arrow.uturn.backward", label: "撤销", enabled: editor.canUndo) {
                viewModel.undoRoomEdit()
            }
            iconButton(symbol: "arrow.uturn.forward", label: "重做", enabled: editor.canRedo) {
                viewModel.redoRoomEdit()
            }
            iconButton(symbol: "wand.and.stars", label: "整理", enabled: true) {
                viewModel.tidyUpRoom()
            }

            Rectangle()
                .fill(HomePalette.cream.swiftUIColor.opacity(0.08))
                .frame(width: 1, height: 22)

            if let definition = editor.selectedDefinition {
                iconButton(symbol: "rotate.right", label: "转 45°", enabled: true) {
                    viewModel.rotateSelectedRoomItem()
                }
                iconButton(symbol: "square.on.square", label: "复制", enabled: true) {
                    viewModel.duplicateSelectedRoomItem()
                }
                iconButton(
                    symbol: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                    label: "翻转",
                    enabled: definition.mirrorable
                ) {
                    viewModel.mirrorSelectedRoomItem()
                }
                iconButton(symbol: "trash", label: "收起", enabled: true) {
                    viewModel.deleteSelectedRoomItem()
                }

                if definition.colorable {
                    Rectangle()
                        .fill(HomePalette.cream.swiftUIColor.opacity(0.08))
                        .frame(width: 1, height: 22)
                    colorSwatches
                }

                Spacer(minLength: 0)

                Text(surfaceLabel(definition))
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.4))
            } else {
                // 没选中东西时，把"转/复制/翻转/收起"整组收起来 ——
                // 六个灰按钮排一行，看起来像界面坏了，不如直接告诉玩家下一步做什么。
                Spacer(minLength: 0)

                HStack(spacing: 5) {
                    Image(systemName: "hand.tap.fill")
                        .font(.system(size: 9, weight: .bold))
                    Text("点屋里的家具调整，或从左侧家具库挑一件放进屋里")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                }
                .foregroundStyle(HomePalette.cream.swiftUIColor.opacity(0.34))
            }
        }
        .frame(height: 30)
    }

    /// 右下角那行状态。摞起来的时候告诉玩家它现在离地多高 ——
    /// 否则家具悬在半空看起来像渲染错位。
    private func surfaceLabel(_ definition: RoomItemDefinition) -> String {
        if definition.surface == .wall { return "挂在墙上" }
        if definition.surface == .ceiling { return "吊在天花板" }
        let elevation = editor.selectedPlacement?.elevation ?? 0
        guard elevation > 0.02 else { return "落地摆放" }
        return "摞在 \(Int((elevation * 100).rounded())) cm 高处"
    }

    private var colorSwatches: some View {        HStack(spacing: 5) {
            ForEach(RoomItemArt.swatches, id: \.self) { hex in
                let isSelected = editor.selectedPlacement?.colorHex == hex
                Button {
                    viewModel.recolorSelectedRoomItem(isSelected ? nil : hex)
                } label: {
                    Circle()
                        .fill(Color(nsColor: RoomItemArt.color(fromHex: hex) ?? .white))
                        .frame(width: 16, height: 16)
                        .overlay(
                            Circle()
                                .stroke(
                                    isSelected
                                        ? HomePalette.lamp.swiftUIColor
                                        : HomePalette.cream.swiftUIColor.opacity(0.18),
                                    lineWidth: isSelected ? 2 : 1
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func iconButton(
        symbol: String,
        label: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                Text(label)
                    .font(.system(size: 8, weight: .medium, design: .rounded))
            }
            .foregroundStyle(
                enabled
                    ? HomePalette.cream.swiftUIColor.opacity(0.85)
                    : HomePalette.cream.swiftUIColor.opacity(0.30)
            )
            .frame(width: 38, height: 30)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(HomePalette.cream.swiftUIColor.opacity(enabled ? 0.07 : 0.045))
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
