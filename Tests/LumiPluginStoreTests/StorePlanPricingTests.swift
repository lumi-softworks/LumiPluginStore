import Foundation
import Testing
@testable import LumiPluginStore

/// 订阅档位定价的测试。
@Suite("商店档位定价")
struct StorePlanPricingTests {

    private func product(
        id: String,
        price: String,
        value: Int?,
        unit: StoreProductDisplay.PeriodUnit?
    ) -> StoreProductDisplay {
        StoreProductDisplay(
            id: id,
            displayName: id,
            displayPrice: price,
            isSubscription: true,
            subscriptionPeriodValue: value,
            subscriptionPeriodUnit: unit
        )
    }

    // MARK: - 价格解析

    /// 前置货币符号：`US$28.00` → 符号在前，2 位小数。
    @Test
    func parsesPrefixedPrice() throws {
        let format = try #require(
            StorePlanPricing.parsePrice("US$28.00", locale: Locale(identifier: "en_US"))
        )

        #expect(format.amount == 28)
        #expect(format.prefix == "US$")
        #expect(format.suffix.isEmpty)
        #expect(format.fractionDigits == 2)
    }

    /// 后置货币符号：`28,00 €` → 符号在后，小数逗号。
    @Test
    func parsesSuffixedPrice() throws {
        let format = try #require(
            StorePlanPricing.parsePrice("28,00 €", locale: Locale(identifier: "de_DE"))
        )

        #expect(format.amount == 28)
        #expect(format.prefix.isEmpty)
        #expect(format.suffix == " €")
        #expect(format.fractionDigits == 2)
    }

    /// 无小数位且带千分位的价格：`¥1,200` → 1200，0 位小数。
    @Test
    func parsesGroupedIntegerPrice() throws {
        let format = try #require(
            StorePlanPricing.parsePrice("¥1,200", locale: Locale(identifier: "ja_JP"))
        )

        #expect(format.amount == 1200)
        #expect(format.prefix == "¥")
        #expect(format.fractionDigits == 0)
    }

    /// 不含数字的价格（免费商品）无法解析。
    @Test
    func rejectsPriceWithoutNumber() {
        #expect(StorePlanPricing.parsePrice("Free") == nil)
    }

    // MARK: - 推荐档位

    /// 年付月价更低 → 推荐年付，并给出省幅。
    @Test
    func recommendsCheaperAnnualPlanWithSavings() {
        let monthly = product(
            id: "pro.monthly",
            price: "US$9.00",
            value: 1,
            unit: .month
        )
        let yearly = product(
            id: "pro.yearly",
            price: "US$84.00",
            value: 1,
            unit: .year
        )

        let result = StorePlanPricing.recommendation(
            for: [monthly, yearly],
            locale: Locale(identifier: "en_US")
        )

        #expect(result.recommendedProductID == "pro.yearly")
        #expect(result.savingsPercent == 22)
    }

    /// 月价相同时推荐更长的周期，且不虚构省幅。
    @Test
    func tiePrefersLongerPeriodWithoutSavings() {
        let monthly = product(
            id: "pro.monthly",
            price: "US$10.00",
            value: 1,
            unit: .month
        )
        let yearly = product(
            id: "pro.yearly",
            price: "US$120.00",
            value: 1,
            unit: .year
        )

        let result = StorePlanPricing.recommendation(
            for: [monthly, yearly],
            locale: Locale(identifier: "en_US")
        )

        #expect(result.recommendedProductID == "pro.yearly")
        #expect(result.savingsPercent == nil)
    }

    /// 只有一个可换算档位时不给推荐。
    @Test
    func singlePlanHasNoRecommendation() {
        let monthly = product(
            id: "pro.monthly",
            price: "US$9.00",
            value: 1,
            unit: .month
        )

        let result = StorePlanPricing.recommendation(
            for: [monthly],
            locale: Locale(identifier: "en_US")
        )

        #expect(result.recommendedProductID == nil)
        #expect(result.savingsPercent == nil)
    }

    // MARK: - 折算月价

    /// 年付折算成月价，并沿用原价格的符号与精度。
    @Test
    func monthlyEquivalentKeepsCurrencyFormat() {
        let yearly = product(
            id: "pro.yearly",
            price: "US$28.00",
            value: 1,
            unit: .year
        )

        let text = StorePlanPricing.monthlyEquivalentText(
            for: yearly,
            locale: Locale(identifier: "en_US")
        )

        #expect(text == "US$2.33")
    }

    /// 月付与周付不展示折算月价。
    @Test
    func monthlyEquivalentOnlyForLongerPeriods() {
        let monthly = product(
            id: "pro.monthly",
            price: "US$9.00",
            value: 1,
            unit: .month
        )
        let weekly = product(
            id: "pro.weekly",
            price: "US$2.50",
            value: 1,
            unit: .week
        )

        #expect(StorePlanPricing.monthlyEquivalentText(for: monthly) == nil)
        #expect(StorePlanPricing.monthlyEquivalentText(for: weekly) == nil)
    }

    /// 周期折算：周按 7/30 月，年按 12 月，天不可折算。
    @Test
    func convertsPeriodsToMonths() {
        #expect(StorePlanPricing.months(value: 1, unit: .month) == 1)
        #expect(StorePlanPricing.months(value: 1, unit: .year) == 12)
        #expect(StorePlanPricing.months(value: 1, unit: .day) == nil)
        #expect(StorePlanPricing.months(value: nil, unit: .month) == nil)
        #expect(StorePlanPricing.months(value: 0, unit: .month) == nil)
    }
}
