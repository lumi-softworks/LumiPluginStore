import Foundation
import LumiUI
import SwiftUI

// MARK: - 商店设置页

/// 商店设置页：订阅状态、版本权益、商品方案与恢复购买入口。
///
/// 与「通用」「外观」等设置页使用同一套 LumiUI 组件
/// （`AppSettingsContentScaffold` + `AppSettingSection` + `AppSettingRow`），
/// 侧栏、分组卡片与留白节奏与其他设置页一致。
///
/// ## 信息顺序
///
/// 先给状态（我现在是什么版本），再给差异（专业版多了什么），
/// 最后才是价格与方案。价格出现之前用户已经能判断值不值得买。
public struct StoreSettingsView: View {

    /// 商店状态容器。
    ///
    /// ## 为什么是 `@ObservedObject` 而不是 `@State`
    ///
    /// `@State` 只**存储**引用、**不订阅**对象内部变化。商品加载完成时
    /// 改的是 ViewModel 内部的 `@Published` 属性（`productGroups`、
    /// `isLoading`），若视图只持有引用，SwiftUI 不会重绘，界面会永远
    /// 停在「正在加载订阅选项…」那一帧。
    @ObservedObject private var viewModel: StoreViewModel

    /// 商店配置（功能清单、法律链接、订阅管理地址）。
    private let configuration: LumiStoreConfiguration

    /// 创建商店设置页。
    ///
    /// - Parameters:
    ///   - viewModel: 商店状态容器（由插件持有，插件级共享）。
    ///   - configuration: 商店配置。
    public init(viewModel: StoreViewModel, configuration: LumiStoreConfiguration) {
        self.viewModel = viewModel
        self.configuration = configuration
    }

    public var body: some View {
        StoreSettingsContent(viewModel: viewModel, configuration: configuration)
            .task {
                await viewModel.loadProducts()
            }
    }
}

// MARK: - Store Settings Content

/// 商店设置页的内容（可注入 ViewModel，便于预览与测试）。
struct StoreSettingsContent: View {
    @LumiTheme private var theme

    @State private var isShowingRestore = false

    /// 商店状态容器。
    ///
    /// 由外层 `StoreSettingsView` 以 `@ObservedObject` 注入——这里再声明
    /// 一层是必要的：`StoreSettingsContent` 接收的是对象引用，若自己
    /// 用 `@State` 存，订阅就断了，加载完成后不会重绘。
    @ObservedObject var viewModel: StoreViewModel

    /// 商店配置。
    let configuration: LumiStoreConfiguration

    var body: some View {
        AppSettingsContentScaffold(maxContentWidth: nil) {
            VStack(alignment: .leading, spacing: AppUI.Spacing.lg) {
                subscriptionSection
                benefitsSection
                restoreSection
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(isPresented: $isShowingRestore) {
            StoreRestoreView(
                state: viewModel.restoreState,
                error: viewModel.restoreError,
                onRestore: {
                    Task { await viewModel.restore() }
                },
                onReset: {
                    viewModel.resetRestoreState()
                }
            )
        }
    }

    // MARK: - 订阅信息

    /// 订阅信息：当前版本、状态与到期时间合并为一行。
    ///
    /// 旧实现把「当前方案 / 订阅状态 / 到期时间」拆成三行，同一件事说了
    /// 三遍。合并后一行读完，专业版用户在此直接进入系统订阅管理。
    private var subscriptionSection: some View {
        AppSettingSection(title: storeLocalization.string("Subscription Information")) {
            AppSettingRow(
                title: storeLocalization.string("Current Plan"),
                description: subscriptionDescription,
                icon: "star.fill"
            ) {
                // 窄屏放不下「版本徽标 + 管理按钮」时改为竖排，避免挤掉标题。
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AppUI.Spacing.sm) {
                        planBadge
                        manageButton
                    }

                    VStack(alignment: .trailing, spacing: 6) {
                        planBadge
                        manageButton
                    }
                }
            }
        }
    }

    private var subscriptionDescription: String {
        guard viewModel.isPro else {
            return storeLocalization.string("You are using the free plan")
        }
        if let expiresAt = viewModel.expiresAt {
            return String(
                format: storeLocalization.string("Active until %@"),
                expiresAt.formatted(date: .abbreviated, time: .omitted)
            )
        }
        return storeLocalization.string("Subscription is active, thank you for your support")
    }

    @ViewBuilder
    private var manageButton: some View {
        if viewModel.isPro {
            AppButton(
                storeLocalization.string("Manage Subscription"),
                style: .secondary,
                size: .small
            ) {
                StoreSubscriptionManagement.open(
                    fallbackURL: configuration.presentation.manageSubscriptionsURL
                )
            }
        }
    }

    private var planBadge: some View {
        HStack(spacing: 6) {
            Text(viewModel.tierDisplayName)
                .font(AppUI.Typography.footnote)
                .foregroundStyle(theme.textSecondary)

            Text(viewModel.isPro
                 ? storeLocalization.string("Active")
                 : storeLocalization.string("Free"))
                .font(AppUI.Typography.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(viewModel.isPro ? theme.success : theme.textSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule(style: .continuous)
                        .fill((viewModel.isPro ? theme.success : theme.textSecondary).opacity(0.14))
                )
        }
    }

    // MARK: - 权益与购买

    /// 权益矩阵、方案列表与订阅条款。
    ///
    /// 已订阅用户不再展示可购方案——重复叫卖既冗余，也容易让用户误以为
    /// 自己还没买。恢复入口保留在页面底部，用于换机找回权益。
    private var benefitsSection: some View {
        AppSettingSection(title: storeLocalization.string("In-App Purchases")) {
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
                        autoRenewDisclosure
                    }
                }

                StoreLegalLinksView(links: configuration.presentation.legal)
            }
            .padding(.vertical, AppUI.Spacing.xs)
        }
    }

    /// 自动续订说明：App Store 审核要求订阅说明与实际扣费规则一致。
    private var autoRenewDisclosure: some View {
        Text(storeLocalization.string("Subscriptions renew automatically unless canceled at least 24 hours before the end of the current period. You can manage or cancel your subscription anytime in your App Store account settings."))
            .font(AppUI.Typography.caption2)
            .foregroundStyle(theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - 恢复购买

    /// 恢复购买入口。
    private var restoreSection: some View {
        AppSettingSection {
            AppSettingRow(
                title: storeLocalization.string("Restore Purchase"),
                description: storeLocalization.string("Restore purchases made on other devices"),
                icon: "arrow.clockwise"
            ) {
                AppButton(
                    storeLocalization.string("Restore"),
                    systemImage: "arrow.clockwise",
                    style: .secondary,
                    size: .small
                ) {
                    isShowingRestore = true
                }
            }
        }
    }
}
