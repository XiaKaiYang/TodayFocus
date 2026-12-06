import AppKit
import SwiftUI

struct AvatarPresetItem: Identifiable, Sendable {
    let id: String
    let name: String
    let emoji: String
    let gradientColors: [Color]
}

enum AvatarRegistry {
    static let presets: [AvatarPresetItem] = [
        AvatarPresetItem(id: "avatar:cat", name: "萌猫", emoji: "🐱", gradientColors: [.orange.opacity(0.4), .pink.opacity(0.3)]),
        AvatarPresetItem(id: "avatar:fox", name: "灵狐", emoji: "🦊", gradientColors: [.orange.opacity(0.5), .yellow.opacity(0.3)]),
        AvatarPresetItem(id: "avatar:panda", name: "熊猫", emoji: "🐼", gradientColors: [.gray.opacity(0.4), .black.opacity(0.2)]),
        AvatarPresetItem(id: "avatar:lion", name: "雄狮", emoji: "🦁", gradientColors: [.yellow.opacity(0.5), .orange.opacity(0.4)]),
        AvatarPresetItem(id: "avatar:owl", name: "夜枭", emoji: "🦉", gradientColors: [.purple.opacity(0.4), .blue.opacity(0.3)]),
        AvatarPresetItem(id: "avatar:rocket", name: "探索", emoji: "🚀", gradientColors: [.blue.opacity(0.5), .purple.opacity(0.4)]),
        AvatarPresetItem(id: "avatar:target", name: "专注", emoji: "🎯", gradientColors: [.red.opacity(0.5), .orange.opacity(0.3)]),
        AvatarPresetItem(id: "avatar:lightning", name: "极速", emoji: "⚡️", gradientColors: [.yellow.opacity(0.6), .orange.opacity(0.4)]),
        AvatarPresetItem(id: "avatar:leaf", name: "沉静", emoji: "🌿", gradientColors: [.green.opacity(0.5), .teal.opacity(0.3)]),
        AvatarPresetItem(id: "avatar:crown", name: "宗师", emoji: "👑", gradientColors: [.yellow.opacity(0.6), .purple.opacity(0.3)]),
        AvatarPresetItem(id: "avatar:diamond", name: "璀璨", emoji: "💎", gradientColors: [.cyan.opacity(0.5), .blue.opacity(0.4)]),
        AvatarPresetItem(id: "avatar:coffee", name: "咖啡", emoji: "☕️", gradientColors: [.brown.opacity(0.5), .orange.opacity(0.2)])
    ]

    static func preset(for id: String) -> AvatarPresetItem? {
        presets.first { $0.id == id }
    }
}

struct AvatarDisplayView: View {
    let avatarKey: String?
    let size: CGFloat

    var body: some View {
        if let key = avatarKey, let preset = AvatarRegistry.preset(for: key) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: preset.gradientColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Text(preset.emoji)
                    .font(.system(size: size * 0.52))
            }
            .frame(width: size, height: size)
        } else if let key = avatarKey, key.hasPrefix("base64:"), let image = decodeBase64(String(key.dropFirst(7))) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else {
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .foregroundStyle(AppSurfaceTheme.secondaryText)
        }
    }

    private func decodeBase64(_ base64String: String) -> NSImage? {
        guard let data = Data(base64Encoded: base64String) else { return nil }
        return NSImage(data: data)
    }
}

struct AvatarPickerSheet: View {
    @Binding var isPresented: Bool
    let currentAvatar: String
    let onSelect: (String) -> Void

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Text("选择头像")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)

                Spacer()

                Button("关闭") {
                    isPresented = false
                }
                .buttonStyle(AppGlassButtonStyle())
            }

            Text("选择一个风格头像，或从本地上传自定义图片。")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                ForEach(AvatarRegistry.presets) { preset in
                    Button {
                        onSelect(preset.id)
                        isPresented = false
                    } label: {
                        VStack(spacing: 6) {
                            AvatarDisplayView(avatarKey: preset.id, size: 52)
                                .overlay(
                                    Circle()
                                        .stroke(currentAvatar == preset.id ? Color.accentColor : Color.clear, lineWidth: 3)
                                )

                            Text(preset.name)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                        }
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(currentAvatar == preset.id ? Color.accentColor.opacity(0.12) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 8)

            Divider()

            Button {
                pickLocalImage()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 13, weight: .semibold))
                    Text("从本地电脑选择图片…")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(AppGlassButtonStyle())
        }
        .padding(24)
        .frame(width: 360)
        .background(AppCardSurface(style: .elevated, cornerRadius: 22))
    }

    private func pickLocalImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false

        if panel.runModal() == .OK, let url = panel.url, let image = NSImage(contentsOf: url) {
            if let base64 = compressAndEncodeImage(image) {
                onSelect("base64:\(base64)")
                isPresented = false
            }
        }
    }

    private func compressAndEncodeImage(_ image: NSImage) -> String? {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else { return nil }

        // Resize to max 128x128 thumbnail to save DB space
        let targetSize = NSSize(width: 128, height: 128)
        let resized = NSImage(size: targetSize)
        resized.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: targetSize), from: .zero, operation: .copy, fraction: 1.0)
        resized.unlockFocus()

        guard let resizedTiff = resized.tiffRepresentation,
              let resizedBitmap = NSBitmapImageRep(data: resizedTiff),
              let jpegData = resizedBitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.75]) else {
            return nil
        }
        return jpegData.base64EncodedString()
    }
}
