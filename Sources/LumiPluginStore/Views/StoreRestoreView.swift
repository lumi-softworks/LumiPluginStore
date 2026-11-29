import LumiUI
import SwiftUI

// MARK: - Store Restore View

/// 恢复购买面板：说明恢复的前提，并驱动恢复动作。
///
/// ## 为什么是独立面板而不是直接执行
///
/// 「恢复购买」是一个**低频但高影响**的操作：用户点它通常是因为刚换机
/// 或重装应用，期望找回付费权益。如果点一下就立刻执行、失败了也没有
/// 任何反馈，用户无法判断是「本来就没有可恢复的购买」还是「恢复失败了」。
///
/// 因此这里用面板说明前提（同一 Apple ID、商店端已有凭据），并把恢复
/// 结果（进行中 / 成功 / 失败）明确地呈现出来。
struct StoreRestoreView: View {
    @LumiTheme private var theme

    @Environment(\.dismiss) private var dismiss

    let state: StoreRestoreState
    let error: Error?
    let onRestore: () -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppUI.Spacing.md) {
            header

            VStack(alignment: .leading, spacing: AppUI.Spacing.sm) {
                StoreInfoRow(
                    icon: "iphone.and.arrow.forward",
                    title: storeLocalization.string("Cross-Device Restore"),
                    description: storeLocalization.string("Restore purchases made on other devices")
                )

                StoreInfoRow(
                    icon: "person.circle",
                    title: storeLocalization.string("Apple ID Verification"),
                    description: storeLocalization.string("Use the same Apple ID used for purchase")
                )

                StoreInfoRow(
                    icon: "checkmark.circle",
                    title: storeLocalization.string("Feature Restore"),
                    description: storeLocalization.string("Get all purchased features after successful restore")
                )
            }
            .padding(AppUI.Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
                    .fill(theme.textSecondary.opacity(0.06))
            )

            statusBanner

            actions
        }
        .padding(AppUI.Spacing.lg)
        // 自适应宽度：固定 `420` 在 iPhone（最宽 430pt）上会连同 sheet
        // 内边距一起溢出屏幕被裁剪。这里用 `maxWidth` 让面板随可用宽度
        // 收缩，并给一个上限避免在 iPad / macOS 上拉得过宽。
        .frame(maxWidth: 420)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous)
                .fill(theme.elevatedSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous)
                .stroke(theme.appSubtleBorder, lineWidth: 1)
        )
    }

    // MARK: - Subviews

    /// 面板标题。
    private var header: some View {
        HStack(spacing: AppUI.Spacing.sm) {
            Image(systemName: "icloud.and.arrow.down.fill")
                .font(.system(size: 22))
                .foregroundStyle(theme.primary)
                .accessibilityHidden(true)

            Text(storeLocalization.string("Restore Purchase"))
                .font(AppUI.Typography.title3)
                .foregroundStyle(theme.textPrimary)

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(theme.textTertiary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(storeLocalization.string("Close"))
        }
    }

    /// 恢复状态横幅。
    @ViewBuilder
    private var statusBanner: some View {
        switch state {
        case .idle:
            EmptyView()
        case .restoring:
            AppStatusBanner(
                kind: .loading,
                title: storeLocalization.string("Restoring Purchase"),
                message: storeLocalization.string("Please wait, verifying your purchase records…")
            )
        case .success:
            AppStatusBanner(
                kind: .success,
                title: storeLocalization.string("Restore Successful"),
                message: storeLocalization.string("Successfully restored your purchase records, all features unlocked")
            )
        case .nothingFound:
            // 「同步成功」不等于「恢复到了东西」——免费用户点恢复购买
            // 同样会走到这里，因此必须如实说明「没有找到可恢复的购买」。
            AppStatusBanner(
                kind: .warning,
                title: storeLocalization.string("No Purchases Found"),
                message: storeLocalization.string(
                    "No purchases were found for this Apple ID. If you purchased on another device, sign in with the same Apple ID and try again."
                )
            )
        case .failed:
            AppStatusBanner(
                kind: .error,
                title: storeLocalization.string("Restore Failed"),
                message: error?.localizedDescription
                    ?? storeLocalization.string("An error occurred while restoring, please try again later")
            )
        }
    }

    /// 操作按钮。
    @ViewBuilder
    private var actions: some View {
        switch state {
        case .success, .nothingFound:
            HStack(spacing: AppUI.Spacing.sm) {
                AppButton(
                    storeLocalization.string("Done"),
                    systemImage: "checkmark.circle.fill",
                    style: .primary,
                    fillsWidth: true
                ) {
                    dismiss()
                }

                AppButton(
                    storeLocalization.string("Try Again"),
                    systemImage: "arrow.clockwise",
                    style: .secondary,
                    fillsWidth: true
                ) {
                    onReset()
                    onRestore()
                }
            }
        case .failed, .idle:
            AppButton(
                state == .failed
                    ? storeLocalization.string("Retry Restore")
                    : storeLocalization.string("Restore Purchase"),
                systemImage: "arrow.clockwise",
                style: .primary,
                fillsWidth: true
            ) {
                onRestore()
            }
            .disabled(state == .restoring)
        case .restoring:
            EmptyView()
        }
    }
}

// MARK: - Store Info Row

/// 恢复购买面板里的一条说明行。
struct StoreInfoRow: View {
    @LumiTheme private var theme

    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(alignment: .top, spacing: AppUI.Spacing.sm) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundStyle(theme.primary)
                .frame(width: 22)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AppUI.Typography.bodyEmphasized)
                    .foregroundStyle(theme.textPrimary)

                Text(description)
                    .font(AppUI.Typography.caption1)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
