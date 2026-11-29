import LumiUI
import SwiftUI

// MARK: - Store Product List View

/// 商品列表：负责「加载 / 错误 / 空 / 有内容」四种呈现状态。
///
/// ## 为什么状态要显式建模
///
/// 旧实现把「正在加载」和「没有商品」渲染成同一句文字，用户看到的是
/// 一个永远转不出来的「Loading…」。这里的四态各自对应**用户能采取的
/// 下一步动作**：
///
/// - 加载中：等待，不需要操作；
/// - 失败：给「重试」按钮；
/// - 空：说明商店里没有可售商品（可能是商品下架或地区限制）；
/// - 有内容：正常展示。
///
/// ## 失败时保留旧数据
///
/// 刷新失败时**不清空已有商品**，只在顶部叠加一条错误横幅。清空会让
/// 用户误以为商品下架了。
struct StoreProductListView: View {
    @LumiTheme private var theme

    let state: StoreProductListState
    let groups: [StoreProductGroup]
    let loadError: Error?
    let purchaseError: Error?
    let isPurchased: (StoreProductDisplay) -> Bool
    let purchasingProductID: String?
    let onPurchase: (StoreProductDisplay) -> Void
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppUI.Spacing.md) {
            if let loadError, state == .content {
                errorBanner(loadError)
            }

            // 购买错误走**独立横幅**：它的标题必须是「购买失败」，
            // 不能复用「Refresh failed」——那会让用户以为商品下架了。
            if let purchaseError {
                purchaseErrorBanner(purchaseError)
            }

            switch state {
            case .loading:
                loadingState
            case .error:
                errorState
            case .empty:
                emptyState
            case .content:
                contentState
            }
        }
    }

    // MARK: - Subviews

    /// 加载中。
    private var loadingState: some View {
        VStack(spacing: AppUI.Spacing.sm) {
            ProgressView()
                .controlSize(.small)

            Text(storeLocalization.string("Loading subscription options…"))
                .font(AppUI.Typography.footnote)
                .foregroundStyle(theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AppUI.Spacing.xl)
    }

    /// 加载失败（无数据）。
    private var errorState: some View {
        VStack(spacing: AppUI.Spacing.sm) {
            AppStatusBanner(
                kind: .error,
                title: storeLocalization.string("Cannot load subscription options"),
                message: loadError?.localizedDescription
                    ?? storeLocalization.string("Please check your network and try again.")
            )

            AppButton(
                storeLocalization.string("Try Again"),
                systemImage: "arrow.clockwise",
                style: .secondary,
                fillsWidth: true
            ) {
                onRetry()
            }
        }
        .padding(.vertical, AppUI.Spacing.sm)
    }

    /// 加载失败但已有数据：仅提示，不打断浏览。
    private func errorBanner(_ error: Error) -> some View {
        AppStatusBanner(
            kind: .warning,
            title: storeLocalization.string("Refresh failed"),
            message: error.localizedDescription
        )
    }

    /// 购买失败：独立横幅。
    ///
    /// 标题必须是「购买失败」而不是「刷新失败」——购买失败与商品列表
    /// 刷新失败是完全不同的两件事，混用会让用户以为商品下架了。
    private func purchaseErrorBanner(_ error: Error) -> some View {
        AppStatusBanner(
            kind: .error,
            title: storeLocalization.string("Purchase Failed"),
            message: error.localizedDescription
        )
    }

    /// 无商品。
    private var emptyState: some View {
        VStack(spacing: AppUI.Spacing.sm) {
            Image(systemName: "cart.circle")
                .font(.system(size: 44))
                .foregroundStyle(theme.textTertiary)
                .accessibilityHidden(true)

            Text(storeLocalization.string("No subscription options available"))
                .font(AppUI.Typography.bodyEmphasized)
                .foregroundStyle(theme.textSecondary)

            Text(storeLocalization.string("Subscription options will appear here once they are available in the App Store."))
                .font(AppUI.Typography.footnote)
                .foregroundStyle(theme.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AppUI.Spacing.xl)
    }

    /// 有商品。
    private var contentState: some View {
        VStack(alignment: .leading, spacing: AppUI.Spacing.md) {
            ForEach(groups) { group in
                StoreProductGroupSection(
                    group: group,
                    isPurchased: isPurchased,
                    purchasingProductID: purchasingProductID,
                    onPurchase: onPurchase
                )
            }
        }
    }
}
