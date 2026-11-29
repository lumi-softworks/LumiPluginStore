import LumiUI
import SwiftUI

// MARK: - 商品卡片

/// 商品卡片：单个订阅档位的价格、周期与购买入口。
///
/// ## 推荐档位的呈现
///
/// 组内月价最低的档位带「推荐」徽标、省幅与主按钮，其余档位用次按钮
/// 降权。用户不需要自己换算年付与月付哪个划算。
///
/// ## 已购商品保留原位
///
/// 已购档位不隐藏，而是标记「已订阅」——隐藏会让用户以为订阅丢了，
/// 转而去做恢复购买。
struct StoreProductCard: View {
    @LumiTheme private var theme

    let product: StoreProductDisplay
    let isPurchased: Bool
    let isPurchasing: Bool
    let isRecommended: Bool
    let savingsPercent: Int?
    let onPurchase: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppUI.Spacing.sm) {
            titleRow
            priceRow

            if !isPurchased, let equivalent = StorePlanPricing.monthlyEquivalentText(for: product) {
                Text(String(format: storeLocalization.string("Equivalent to %@ per month"), equivalent))
                    .font(AppUI.Typography.caption1)
                    .foregroundStyle(theme.textTertiary)
            }

            if let offer = product.introductoryOffer {
                trialLabel(offer)
            }

            purchaseButton
                .padding(.top, 2)
        }
        .padding(AppUI.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
                .fill(backgroundColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
                .stroke(borderColor, lineWidth: 1)
        )
    }

    // MARK: - Subviews

    private var titleRow: some View {
        HStack(spacing: AppUI.Spacing.xs) {
            Text(product.displayName)
                .font(AppUI.Typography.bodyEmphasized)
                .foregroundStyle(theme.textPrimary)

            if isRecommended, !isPurchased {
                recommendedBadge
            }

            Spacer(minLength: 0)
        }
    }

    private var priceRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(product.displayPrice)
                .font(AppUI.Typography.title3)
                .foregroundStyle(theme.primary)

            if let period = periodLabel {
                Text(period)
                    .font(AppUI.Typography.caption1)
                    .foregroundStyle(theme.textSecondary)
            }

            Spacer(minLength: 0)

            if !isPurchased, let savingsPercent {
                savingsBadge(percent: savingsPercent)
            }
        }
    }

    private var recommendedBadge: some View {
        Text(storeLocalization.string("Recommended"))
            .font(AppUI.Typography.caption2)
            .fontWeight(.semibold)
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(theme.primary)
            )
    }

    private func savingsBadge(percent: Int) -> some View {
        Text(String(format: storeLocalization.string("Save %lld%%"), percent))
            .font(AppUI.Typography.caption2)
            .fontWeight(.semibold)
            .foregroundStyle(theme.success)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(theme.success.opacity(0.14))
            )
    }

    /// 试用优惠说明。
    ///
    /// 机制层只给出试用周期与计费方式，没有折算金额，因此这里用
    /// **不含价格**的表述——宁可信息少，也不编造一个试用金额。
    @ViewBuilder
    private func trialLabel(_ offer: StoreProductDisplay.IntroductoryOffer) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "gift.fill")
                .font(.system(size: 10))
                .accessibilityHidden(true)

            Text(trialText(offer))
                .font(AppUI.Typography.caption1)
        }
        .foregroundStyle(theme.primary)
    }

    private func trialText(_ offer: StoreProductDisplay.IntroductoryOffer) -> String {
        guard offer.periodValue > 0 else {
            return storeLocalization.string("Includes a free trial")
        }
        let period = "\(offer.periodValue)\(offer.periodUnit.localizedName())"
        return String(format: storeLocalization.string("Free trial for %@"), period)
    }

    @ViewBuilder
    private var purchaseButton: some View {
        if isPurchasing {
            HStack {
                Spacer()
                ProgressView()
                    .controlSize(.small)
                Spacer()
            }
            .frame(height: 26)
        } else if isPurchased {
            Text(storeLocalization.string("Subscribed"))
                .font(AppUI.Typography.bodyEmphasized)
                .foregroundStyle(theme.success)
                .frame(maxWidth: .infinity, minHeight: 26)
        } else {
            AppButton(subscribeTitle, style: isRecommended ? .primary : .secondary, fillsWidth: true) {
                onPurchase()
            }
        }
    }

    // MARK: - Styling

    private var backgroundColor: Color {
        if isPurchased { return theme.success.opacity(0.06) }
        if isRecommended { return theme.primary.opacity(0.06) }
        return theme.appListRowBackground
    }

    private var borderColor: Color {
        if isPurchased { return theme.success.opacity(0.35) }
        if isRecommended { return theme.primary.opacity(0.35) }
        return theme.appSubtleBorder
    }

    private var subscribeTitle: String {
        guard let unit = product.subscriptionPeriodUnit else {
            return storeLocalization.string("Subscribe")
        }

        switch unit {
        case .year: return storeLocalization.string("Subscribe Annually")
        case .month: return storeLocalization.string("Subscribe Monthly")
        default: return storeLocalization.string("Subscribe")
        }
    }

    /// 订阅周期的文案（「Per year」）。
    private var periodLabel: String? {
        guard let value = product.subscriptionPeriodValue,
              value > 0,
              let unit = product.subscriptionPeriodUnit else { return nil }

        switch unit {
        case .day:
            return value > 1
                ? String(format: storeLocalization.string("Every %lld days"), value)
                : storeLocalization.string("Per day")
        case .week:
            return value > 1
                ? String(format: storeLocalization.string("Every %lld weeks"), value)
                : storeLocalization.string("Per week")
        case .month:
            return value > 1
                ? String(format: storeLocalization.string("Every %lld months"), value)
                : storeLocalization.string("Per month")
        case .year:
            return value > 1
                ? String(format: storeLocalization.string("Every %lld years"), value)
                : storeLocalization.string("Per year")
        }
    }
}

// MARK: - 订阅组区块

/// 订阅组区块：组内档位依次列出，并标出推荐档位。
///
/// 组标题只在有多个组时才有意义——单组时标题是噪音，直接跳过。
struct StoreProductGroupSection: View {
    @LumiTheme private var theme

    let group: StoreProductGroup
    let isPurchased: (StoreProductDisplay) -> Bool
    let purchasingProductID: String?
    let onPurchase: (StoreProductDisplay) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppUI.Spacing.sm) {
            if !group.name.isEmpty {
                Text(displayName)
                    .font(AppUI.Typography.caption1)
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.textSecondary)
                    .textCase(.uppercase)
            }

            VStack(spacing: AppUI.Spacing.sm) {
                ForEach(group.products) { product in
                    StoreProductCard(
                        product: product,
                        isPurchased: isPurchased(product),
                        isPurchasing: purchasingProductID == product.id,
                        isRecommended: recommendation.recommendedProductID == product.id,
                        savingsPercent: recommendation.recommendedProductID == product.id
                            ? recommendation.savingsPercent
                            : nil,
                        onPurchase: { onPurchase(product) }
                    )
                }
            }
        }
    }

    private var recommendation: StorePlanRecommendation {
        StorePlanPricing.recommendation(for: group.products)
    }

    /// 组标题的展示名。
    ///
    /// 有订阅组的商品，组名来自 App Store 后台，本身已是本地化的；
    /// 无订阅组的商品会落到占位组，其名称是转换器给出的英文常量，
    /// 需要在视图层本地化。
    private var displayName: String {
        guard group.id == StoreProductDisplayMapper.unknownGroupID else {
            return group.name
        }
        return storeLocalization.string("Subscriptions")
    }
}
