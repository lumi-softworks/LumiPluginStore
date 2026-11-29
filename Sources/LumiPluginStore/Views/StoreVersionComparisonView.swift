import LumiUI
import SwiftUI

// MARK: - 版本对比

/// 版本权益矩阵：按功能逐行对比免费版与专业版。
///
/// 相比「两条并列清单」，同一功能在两列同时出现，用户能直接看出
/// 专业版多了什么，不会把「专业版没提到的功能」误读为专业版更少。
/// 矩阵直接铺在设置页分组内，价格出现之前先让用户看到差异。
struct StoreVersionComparisonView: View {
    @LumiTheme private var theme

    /// 当前是否已订阅专业版：仅影响标题文案。
    var isPro: Bool = false

    /// 功能清单（由 App 提供，已本地化）。
    var rows: [LumiStoreFeatureRow] = []

    private let freeColumnWidth: CGFloat = 76
    private let proColumnWidth: CGFloat = 96

    var body: some View {
        VStack(alignment: .leading, spacing: AppUI.Spacing.md) {
            header
            matrix
        }
        .padding(AppUI.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: AppUI.Spacing.sm) {
            Image(systemName: "sparkles")
                .foregroundStyle(theme.primary)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(storeLocalization.string(isPro ? "Your Pro benefits" : "Upgrade to Pro"))
                    .font(AppUI.Typography.bodyEmphasized)
                    .foregroundStyle(theme.textPrimary)

                Text(storeLocalization.string(isPro
                     ? "You have unlocked all Pro features"
                     : "One subscription unlocks all Pro features"))
                    .font(AppUI.Typography.caption1)
                    .foregroundStyle(theme.textSecondary)
            }
        }
    }

    // MARK: - Matrix

    private var matrix: some View {
        VStack(spacing: 0) {
            headerRow
            ForEach(rows) { row in
                Divider()
                rowView(row)
            }
        }
        .background(alignment: .trailing) {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
                .fill(theme.primary.opacity(0.07))
                .frame(width: proColumnWidth)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 0) {
            Text(storeLocalization.string("Features"))
                .font(AppUI.Typography.caption2)
                .foregroundStyle(theme.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)

            headerCell(
                icon: "person.fill",
                title: storeLocalization.string("Free"),
                tint: theme.textSecondary
            )
            .frame(width: freeColumnWidth)

            headerCell(
                icon: "crown.fill",
                title: storeLocalization.string("Pro"),
                tint: theme.primary
            )
            .frame(width: proColumnWidth)
        }
        .padding(.bottom, 4)
    }

    private func headerCell(icon: String, title: String, tint: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 9))
                .accessibilityHidden(true)

            Text(title)
                .font(AppUI.Typography.caption2)
                .fontWeight(.semibold)
        }
        .foregroundStyle(tint)
        .frame(maxWidth: .infinity)
    }

    private func rowView(_ row: LumiStoreFeatureRow) -> some View {
        HStack(spacing: 0) {
            Text(row.title)
                .font(AppUI.Typography.caption1)
                .foregroundStyle(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, AppUI.Spacing.sm)
                .padding(.vertical, 9)

            cell(row.free, tint: theme.textSecondary)
                .frame(width: freeColumnWidth)

            cell(row.pro, tint: theme.primary)
                .frame(width: proColumnWidth)
        }
    }

    @ViewBuilder
    private func cell(_ value: LumiStoreFeatureRow.Cell, tint: Color) -> some View {
        Group {
            switch value {
            case .check:
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                    .accessibilityLabel(storeLocalization.string("Included"))
            case .text(let text):
                Text(text)
                    .font(AppUI.Typography.caption1)
                    .fontWeight(.semibold)
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            case .none:
                Text(verbatim: "—")
                    .font(AppUI.Typography.caption1)
                    .foregroundStyle(theme.textTertiary)
                    .accessibilityLabel(storeLocalization.string("Not included"))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
    }
}
