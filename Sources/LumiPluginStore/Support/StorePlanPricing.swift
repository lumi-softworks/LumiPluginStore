import Foundation

// MARK: - 方案推荐

/// 订阅组内的推荐档位与省幅。
struct StorePlanRecommendation: Equatable {
    /// 推荐档位的商品 ID；没有可比较的档位时为 nil。
    let recommendedProductID: String?
    /// 推荐档相对月付的节省比例（1–99）；无法比较或没有节省时为 nil。
    let savingsPercent: Int?
}

/// 展示价的数值与货币符号拆解。
///
/// 商品模型只提供本地化价格字符串（如「US$28.00」「28,00 €」），要比较
/// 档位或重排折算价格，必须先把数值与货币符号分开，再按原样拼回。
struct StorePriceFormat: Equatable {
    /// 数值部分。
    let amount: Decimal
    /// 货币符号前缀（保含原始空格）。
    let prefix: String
    /// 货币符号后缀（保含原始空格）。
    let suffix: String
    /// 原价的小数位数，用于折算价保持同样的精度。
    let fractionDigits: Int
}

/// 订阅档位定价策略：找出组内「每月价格最低」的档位，并计算年付省幅。
///
/// 纯值计算，视图只消费结果；便于单元测试覆盖。
enum StorePlanPricing {
    /// 周期折算为「月」的倍数；天无法稳定折算，返回 nil。
    static func months(value: Int?, unit: StoreProductDisplay.PeriodUnit?) -> Decimal? {
        guard let value, value > 0, let unit else { return nil }
        switch unit {
        case .week:
            return Decimal(value) * 7 / 30
        case .month:
            return Decimal(value)
        case .year:
            return Decimal(value) * 12
        case .day:
            return nil
        }
    }

    /// 计算组内推荐档位。
    ///
    /// 至少有两个可换算月价的档位时才给推荐——只有一个档位时「推荐」
    /// 只是噪音。月价相同时优先推荐更长的周期（年付）。
    static func recommendation(
        for products: [StoreProductDisplay],
        locale: Locale = .current
    ) -> StorePlanRecommendation {
        let priced = products.compactMap { product
            -> (product: StoreProductDisplay, months: Decimal, monthlyPrice: Decimal)? in
            guard let months = months(
                value: product.subscriptionPeriodValue,
                unit: product.subscriptionPeriodUnit
            ),
            months > 0,
            let format = parsePrice(product.displayPrice, locale: locale) else { return nil }
            return (product, months, format.amount / months)
        }

        guard priced.count >= 2,
              let best = priced.min(by: { lhs, rhs in
                  if lhs.monthlyPrice != rhs.monthlyPrice { return lhs.monthlyPrice < rhs.monthlyPrice }
                  if lhs.months != rhs.months { return lhs.months > rhs.months }
                  return lhs.product.id < rhs.product.id
              }) else {
            return StorePlanRecommendation(recommendedProductID: nil, savingsPercent: nil)
        }

        return StorePlanRecommendation(
            recommendedProductID: best.product.id,
            savingsPercent: savingsPercent(annual: best, in: priced)
        )
    }

    /// 折算后的每月价格文案（如「US$2.33」「2,33 €」）。
    ///
    /// 重排时沿用原价格的货币符号与前后位置：不同地区把符号放在数字
    /// 前后、用空格分隔的习惯都保留。
    static func monthlyEquivalentText(
        for product: StoreProductDisplay,
        locale: Locale = .current
    ) -> String? {
        guard let months = months(
            value: product.subscriptionPeriodValue,
            unit: product.subscriptionPeriodUnit
        ),
        months > 1,
        let format = parsePrice(product.displayPrice, locale: locale) else { return nil }

        return formatValue(format.amount / months, like: format, locale: locale)
    }

    // MARK: - 价格解析

    /// 把本地化价格字符串拆成数值与货币符号。
    static func parsePrice(_ text: String, locale: Locale = .current) -> StorePriceFormat? {
        guard let range = numericRange(in: text) else { return nil }

        let core = String(text[range])
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal

        guard let number = formatter.number(from: core) else { return nil }
        let amount = number.decimalValue
        guard amount > 0 else { return nil }

        let decimalSeparator = locale.decimalSeparator ?? "."
        let fractionDigits: Int = {
            guard let separator = decimalSeparator.first,
                  let last = core.lastIndex(of: separator) else { return 0 }
            let digits = String(core[core.index(after: last)...])
            return min(digits.count, 3)
        }()

        return StorePriceFormat(
            amount: amount,
            prefix: String(text[..<range.lowerBound]),
            suffix: String(text[range.upperBound...]),
            fractionDigits: fractionDigits
        )
    }

    /// 数值按原价格的精度与符号格式重排。
    private static func formatValue(
        _ amount: Decimal,
        like format: StorePriceFormat,
        locale: Locale
    ) -> String {
        var value = amount
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, format.fractionDigits, .plain)

        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = format.fractionDigits
        formatter.maximumFractionDigits = format.fractionDigits

        let number = formatter.string(from: NSDecimalNumber(decimal: rounded))
            ?? NSDecimalNumber(decimal: rounded).stringValue
        return format.prefix + number + format.suffix
    }

    /// 价格字符串中数值部分的区间。
    ///
    /// 数值可能带分组空格（如「1 234,56」），因此区间的两端都以
    /// 数字为界，首尾的数字一定属于数值。
    private static func numericRange(in text: String) -> Range<String.Index>? {
        guard let start = text.firstIndex(where: { $0.isNumber }) else { return nil }

        var end = text.index(after: start)
        while end < text.endIndex, text[end].isNumber || isNumericSeparator(text[end]) {
            end = text.index(after: end)
        }

        while end > start, !text[text.index(before: end)].isNumber {
            end = text.index(before: end)
        }

        return start..<end
    }

    private static func isNumericSeparator(_ character: Character) -> Bool {
        switch character {
        case ".", ",", "'", "’", " ", "\u{00A0}", "\u{202F}", "\u{2009}":
            return true
        default:
            return false
        }
    }

    // MARK: - 省幅

    /// 年付档相对月付档的节省比例（四舍五入为整数百分比）。
    ///
    /// 只对「整年 vs 整月」给出省幅：其它组合（如周付与年付）折算后
    /// 未必等价，硬算比例会误导用户。
    private static func savingsPercent(
        annual: (product: StoreProductDisplay, months: Decimal, monthlyPrice: Decimal),
        in priced: [(product: StoreProductDisplay, months: Decimal, monthlyPrice: Decimal)]
    ) -> Int? {
        guard annual.months == 12,
              let monthly = priced.first(where: { $0.months == 1 }),
              monthly.monthlyPrice > 0,
              annual.monthlyPrice < monthly.monthlyPrice else {
            return nil
        }

        let ratio = (monthly.monthlyPrice - annual.monthlyPrice) / monthly.monthlyPrice * 100
        var raw = ratio
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 0, .plain)

        let percent = NSDecimalNumber(decimal: rounded).intValue
        guard percent > 0, percent < 100 else { return nil }
        return percent
    }
}
