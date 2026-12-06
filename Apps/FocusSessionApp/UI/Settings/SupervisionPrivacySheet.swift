import SwiftUI

struct SupervisionPrivacySheet: View {
    @Binding var isPresented: Bool
    let eligibility: SupervisionEligibility

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Text(AppText.tr("Supervision Privacy"))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(AppSurfaceTheme.primaryText)
                Spacer()
                Button(AppText.tr("Done")) { isPresented = false }
                    .buttonStyle(.borderless)
            }

            Text(AppText.tr("supervision.privacy.description"))
                .font(.body)
                .foregroundStyle(AppSurfaceTheme.secondaryText)

            if case .ineligible(let reasons) = eligibility {
                VStack(alignment: .leading, spacing: 12) {
                    Text(AppText.tr("Action Required"))
                        .font(.headline)
                        .foregroundStyle(AppSurfaceTheme.primaryText)

                    ForEach(Array(reasons.enumerated()), id: \.offset) { _, reason in
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(AppDangerPalette.text)
                            Text(reason.localizedDescription)
                                .font(.callout)
                                .foregroundStyle(AppSurfaceTheme.primaryText)
                        }
                    }
                }
            }

            Spacer()
        }
        .padding(28)
        .frame(minWidth: 480, minHeight: 320)
        .background(AppCanvasBackground())
    }
}

extension SupervisionEligibility.IneligibilityReason {
    var localizedDescription: String {
        switch self {
        case .notSignedIn:
            return "请登录以启用监督。"
        case .cameraPermissionDenied:
            return "需要相机权限。请在系统设置中授予权限。"
        case .screenRecordingPermissionDenied:
            return "需要屏幕录制权限。请在系统设置中授予权限。"
        }
    }
}
