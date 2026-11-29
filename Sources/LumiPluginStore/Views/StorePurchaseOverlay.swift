import Foundation
import KitStoreKit
import LumiUI
import ProviderStore
import SwiftUI

// MARK: - Store Purchase Overlay

/// 全局购买面板 overlay。
///
/// overlay 始终挂在根视图上，面板内容由 `isPresented` 控制显隐，因此
/// 「未弹出」时不占位、不拦截交互。
struct StorePurchaseOverlay<Content: View>: View {
    @ObservedObject var presentation: StorePurchasePresentation

    /// 商店状态容器（与设置页共用同一份，保证商品缓存与状态一致）。
    ///
    /// 用 `@ObservedObject` 订阅：商品加载完成时改的是对象内部的
    /// `@Published` 属性，视图必须订阅才能重绘。
    @ObservedObject var viewModel: StoreViewModel

    /// 商店配置。
    let configuration: LumiStoreConfiguration

    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            content()

            if presentation.isPresented {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture { presentation.dismiss() }

                StorePurchaseSheet(
                    presentation: presentation,
                    viewModel: viewModel,
                    configuration: configuration
                )
                .frame(maxWidth: 460)
                .padding(AppUI.Spacing.lg)
            }
        }
    }
}

// MARK: - Store Purchase Sheet

/// 购买面板本体。
///
/// 面板内容与设置页**共用同一份商品列表组件**：面板触发的购买路径和
/// 设置页完全一致（同一份 ViewModel、同一套状态机），因此不存在
/// 「设置页能买、面板里买不了」的不一致。
struct StorePurchaseSheet: View {
    @LumiTheme private var theme

    @ObservedObject var presentation: StorePurchasePresentation

    /// 商店状态容器（与设置页共用同一份）。
    @ObservedObject var viewModel: StoreViewModel

    /// 商店配置。
    let configuration: LumiStoreConfiguration

    var body: some View {
        VStack(alignment: .leading, spacing: AppUI.Spacing.md) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: AppUI.Spacing.md) {
                    StoreVersionComparisonView(
                        isPro: viewModel.isPro,
                        rows: configuration.presentation.featureRows
                    )

                    if !viewModel.isPro {
                        StoreProductListView(
                            state: viewModel.listState,
                            groups: viewModel.productGroups,
                            loadError: viewModel.loadError,
                            purchaseError: viewModel.purchaseError,
                            isPurchased: { viewModel.isPurchased($0.id) },
                            purchasingProductID: viewModel.purchasingProductID,
                            onPurchase: { product in
                                Task { await viewModel.purchase(product.id) }
                            },
                            onRetry: {
                                Task { await viewModel.loadProducts() }
                            }
                        )

                        if !viewModel.productGroups.isEmpty {
                            Text(storeLocalization.string("Subscriptions renew automatically unless canceled at least 24 hours before the end of the current period. You can manage or cancel your subscription anytime in your App Store account settings."))
                                .font(AppUI.Typography.caption2)
                                .foregroundStyle(theme.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .frame(maxHeight: 420)

            StoreLegalLinksView(links: configuration.presentation.legal)
        }
        .padding(AppUI.Spacing.lg)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous)
                .fill(theme.elevatedSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous)
                .stroke(theme.appSubtleBorder, lineWidth: 1)
        )
        .task {
            await viewModel.loadProducts()
        }
    }

    /// 面板标题栏。
    private var header: some View {
        HStack(spacing: AppUI.Spacing.sm) {
            Image(systemName: "giftcard.fill")
                .font(.system(size: 20))
                .foregroundStyle(theme.primary)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(storeLocalization.string("Subscriptions"))
                    .font(AppUI.Typography.title3)
                    .foregroundStyle(theme.textPrimary)

                Text(storeLocalization.string("Unlock all premium features"))
                    .font(AppUI.Typography.caption1)
                    .foregroundStyle(theme.textSecondary)
            }

            Spacer()

            Button {
                presentation.dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(theme.textTertiary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(storeLocalization.string("Close"))
        }
    }
}
