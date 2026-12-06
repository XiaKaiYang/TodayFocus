import SwiftUI
import FocusSessionCore

/// 跨 App 全天候感知与 OCR 兜底系统设置面板
public struct PerceptionSettingsView: View {
    #if os(macOS)
    @ObservedObject private var engine = SystemAppPerceptionEngine.shared
    #endif

    public init() {}

    public var body: some View {
        #if os(macOS)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                masterToggleAndStatusCard
                permissionTiersCard
                liveContextInspectorCard
            }
            .padding(28)
        }
        #else
        Text("全天候感知仅支持在 macOS 运行")
            .foregroundStyle(AppSurfaceTheme.secondaryText)
            .padding(28)
        #endif
    }

    #if os(macOS)
    // MARK: - 1. 运行总控与状态卡片

    private var masterToggleAndStatusCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("全天候跨 App 学习感知")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    Text("全天候自动感知阅读的材料、网页与网课，晚上自动聚合生成备考战报，无需手动记录。")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Spacer()

                Toggle("", isOn: $engine.isPerceptionEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }

            Divider()

            // 实时感知胶囊状态条
            HStack(spacing: 12) {
                Text("当前系统状态：")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)

                liveStatusBadge

                Spacer()

                Button {
                    engine.refreshPermissionState()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11))
                        Text("刷新状态")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(AppSurfaceTheme.sandRaised)
                            .overlay(Capsule().stroke(Color.black.opacity(0.06), lineWidth: 0.5))
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(AppSurfaceTheme.sandBase)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black.opacity(0.04), lineWidth: 0.5))
        )
    }

    private var liveStatusBadge: some View {
        HStack(spacing: 8) {
            if !engine.permissionState.isAccessibilityGranted {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                    Text("辅助功能未授权")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                }
                .foregroundStyle(AppSurfaceTheme.invertedText)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.orange))
            } else {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color(red: 0.20, green: 0.75, blue: 0.40))
                        .frame(width: 7, height: 7)

                    if let curr = engine.currentActivity {
                        Text("全天候感知: \(curr.appName)")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)
                            .lineLimit(1)
                    } else {
                        Text("全生态全天候感知中")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }
                }

                if engine.permissionState.isScreenCaptureGranted {
                    Text("OCR 已激活")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.16, green: 0.64, blue: 0.42))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color(red: 0.16, green: 0.64, blue: 0.42).opacity(0.12)))
                } else {
                    Text("OCR 可选")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(AppSurfaceTheme.sandSunken))
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(AppSurfaceTheme.sandRaised)
                .overlay(Capsule().stroke(Color.black.opacity(0.06), lineWidth: 0.5))
        )
    }

    // MARK: - 2. 权限分层设置

    private var permissionTiersCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("感知引擎权限架构")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            // Tier 1: 辅助功能
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(engine.permissionState.isAccessibilityGranted ? Color.green : Color.orange)
                    .frame(width: 26, height: 26)
                    .background(
                        Circle().fill((engine.permissionState.isAccessibilityGranted ? Color.green : Color.orange).opacity(0.12))
                    )

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("主通道：辅助功能 (Accessibility)")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)

                        Text(engine.permissionState.isAccessibilityGranted ? "已就绪" : "待授权")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(engine.permissionState.isAccessibilityGranted ? Color.green : Color.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill((engine.permissionState.isAccessibilityGranted ? Color.green : Color.orange).opacity(0.12)))
                    }

                    Text("通过原生无感 AX 树提取 Safari/Chrome 网页、文档文本及 URL，超低功耗，覆盖 90% 以上日常阅读。")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Spacer()

                if !engine.permissionState.isAccessibilityGranted {
                    Button("去系统设置授权") {
                        AXWindowTextExtractor.requestAccessibilityPermission()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 8).fill(AppSurfaceTheme.sandRaised))

            // Tier 2: 屏幕 OCR
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 15))
                    .foregroundStyle(engine.permissionState.isScreenCaptureGranted ? Color.green : AppSurfaceTheme.coralClay)
                    .frame(width: 26, height: 26)
                    .background(
                        Circle().fill((engine.permissionState.isScreenCaptureGranted ? Color.green : AppSurfaceTheme.coralClay).opacity(0.12))
                    )

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("兜底通道：屏幕录制与离线 OCR")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)

                        Text(engine.permissionState.isScreenCaptureGranted ? "已激活" : "可选")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(engine.permissionState.isScreenCaptureGranted ? Color.green : AppSurfaceTheme.secondaryText)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill((engine.permissionState.isScreenCaptureGranted ? Color.green : AppSurfaceTheme.secondaryText).opacity(0.12)))
                    }

                    Text("当遇到自绘网课（如 B站/腾讯课堂 PPT 板书）或扫描 PDF 时，自动唤醒 Apple Neural Engine 进行离线文字提取。授权后需重启 App（Cmd+Q）生效。")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(AppSurfaceTheme.secondaryText)
                }

                Spacer()

                if !engine.permissionState.isScreenCaptureGranted {
                    Button("配置录屏权限") {
                        VisionTextRecognizer.requestScreenCapturePermission()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 8).fill(AppSurfaceTheme.sandRaised))
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(AppSurfaceTheme.sandBase)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black.opacity(0.04), lineWidth: 0.5))
        )
    }

    // MARK: - 3. 实时上下文监视器

    private var liveContextInspectorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("实时感知监视面板")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AppSurfaceTheme.primaryText)

            if let act = engine.currentActivity {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("活动应用：")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                        Text(act.appName)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.primaryText)

                        Spacer()

                        Text("归属科目：\(act.subject)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.coralClay)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(AppSurfaceTheme.coralClay.opacity(0.12)))
                    }

                    if !act.windowTitle.isEmpty {
                        HStack {
                            Text("窗口标题：")
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                            Text(act.windowTitle)
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                                .lineLimit(1)
                        }
                    }

                    if let url = act.browserUrl {
                        HStack {
                            Text("网页地址：")
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.secondaryText)
                            Text(url)
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                                .lineLimit(1)
                        }
                    }

                    HStack {
                        Text("捕获文本：")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                        let kwStr = act.detectedKeywords.isEmpty ? "常规研读" : act.detectedKeywords.joined(separator: ", ")
                        Text("\(act.extractedText.count) 字符 · 标签: \(kwStr)")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(AppSurfaceTheme.secondaryText)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 8).fill(AppSurfaceTheme.sandRaised))
            } else {
                Text("暂无活跃活动，请切换到浏览器、备忘录或网课软件继续研读。")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.secondaryText)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(AppSurfaceTheme.sandRaised))
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(AppSurfaceTheme.sandBase)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black.opacity(0.04), lineWidth: 0.5))
        )
    }

    #endif
}
