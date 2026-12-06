import AppKit
import SwiftUI

enum CharacterCreatorMode {
    case create
    case edit
}

/// 角色形象创建与换装界面
/// 包装全新 AvatarWardrobeView（换装更衣室），使用 VRoid 原生服饰/发型/面部/配饰资产
struct CharacterCreatorView: View {
    let mode: CharacterCreatorMode
    let initialAppearance: CharacterAppearance
    let onConfirm: (CharacterAppearance) -> Void
    let onCancel: () -> Void

    var body: some View {
        AvatarWardrobeView(
            mode: mode == .create ? .create : .edit,
            initialAppearance: initialAppearance,
            onConfirm: onConfirm,
            onCancel: onCancel
        )
    }
}
