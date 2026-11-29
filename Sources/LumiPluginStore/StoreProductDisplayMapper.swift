import Foundation
import ProviderStore

// MARK: - Product Display Mapper

/// 机制层商品 → 展示模型的转换器。
///
/// ## 为什么转换发生在这一层
///
/// `KitStoreKit` 的商品类型贴着 StoreKit 的形状：周期是一个拼好的
/// 英文字符串、试用只是一个布尔量、组信息散落在每个商品上。这些形状
/// 直接进 UI 会导致每个页面各自做一遍「拆字符串 / 猜试用 / 聚合分组」，
/// 而各页面的拆法很容易不一致（一个说「1 month」，另一个说「monthly」）。
///
/// 把转换收敛到一处，UI 拿到的就是最终形态：**只渲染，不加工**。
///
/// ## 为什么依赖协议而不是机制层具体类型
///
/// 转换器的输入是 `StoreProductSource` 协议而非 `StoreKitProductInfo`：
/// 机制层类型只能由 `StoreKit.Product` 构造，若直接依赖它，展示逻辑
/// 就无法单测（单测必须真的去请求 App Store 才能造出商品）。
public enum StoreProductDisplayMapper {

    /// 订阅组 ID 的占位符。
    ///
    /// StoreKit 在商品没有订阅组信息时（如测试环境、非订阅商品）会给出
    /// `nil`。此时仍需一个稳定的分组键，否则所有无组商品会被聚成
    /// 一个巨大的「未知组」，界面上看起来像 bug。
    public static let unknownGroupID = "lumi.store.group.unknown"

    /// 无组商品的分组展示名。
    public static var unknownGroupName: String {
        storeLocalization.string("Subscriptions")
    }

    /// 把商品转换为展示模型。
    ///
    /// - Parameters:
    ///   - product: 商品来源。
    ///   - catalog: 商品表，用于判定商品授予的档位。
    /// - Returns: 展示模型。
    ///
    /// 档位映射由 App 的商品表决定：共享层不知道哪个商品对应哪个档位。
    public static func display(
        for product: any StoreProductSource,
        catalog: any StoreProductCatalog
    ) -> StoreProductDisplay {
        StoreProductDisplay(
            id: product.id,
            displayName: product.displayName,
            displayPrice: product.displayPrice,
            productDescription: product.productDescription,
            tier: catalog.tier(for: product.id),
            isSubscription: product.isSubscriptionProduct,
            subscriptionPeriodValue: periodValue(from: product.subscriptionPeriodDescription),
            subscriptionPeriodUnit: periodUnit(from: product.subscriptionPeriodDescription),
            introductoryOffer: introductoryOffer(from: product)
        )
    }

    /// 批量转换并按订阅组聚合。
    ///
    /// - Parameters:
    ///   - products: 商品来源。
    ///   - catalog: 商品表。
    /// - Returns: 订阅组列表，组内商品按订阅周期从短到长，组之间按 ID 排序。
    public static func groups(
        for products: [any StoreProductSource],
        catalog: any StoreProductCatalog,
        placeholderProductIDs: Set<String> = []
    ) -> [StoreProductGroup] {
        // 过滤掉占位样例商品：它们不授予任何权益，也不是本 App 的商品，
        // 一旦被误上架到后台就会以「可购买商品」暴露给用户。
        let sellable = products.filter { !placeholderProductIDs.contains($0.id) }
        let displays = sellable.map { display(for: $0, catalog: catalog) }
        return groups(from: displays, source: sellable)
    }

    /// 按订阅组聚合展示模型。
    ///
    /// - Parameters:
    ///   - displays: 展示模型。
    ///   - source: 对应的商品来源（提供组名与组 ID）。
    /// - Returns: 订阅组列表。
    public static func groups(
        from displays: [StoreProductDisplay],
        source: [any StoreProductSource]
    ) -> [StoreProductGroup] {
        // 组名来自机制层；展示模型只保留渲染必需字段，因此这里按商品 ID
        // 对齐两份数据。
        var groupNames: [String: String] = [:]
        for product in source {
            let key = groupKey(for: product)
            if let name = product.subscriptionGroupName, !name.isEmpty {
                groupNames[key] = name
            }
        }

        var grouped: [String: [StoreProductDisplay]] = [:]
        for (display, product) in zip(displays, source) {
            grouped[groupKey(for: product), default: []].append(display)
        }

        return grouped
            .map { key, items in
                StoreProductGroup(
                    id: key,
                    name: groupNames[key] ?? unknownGroupName,
                    products: sortedByPeriod(items)
                )
            }
            .sorted { $0.id < $1.id }
    }

    /// 组内商品排序：按订阅周期从短到长。
    ///
    /// ## 为什么不能按价格字符串排序
    ///
    /// `displayPrice` 是**本地化字符串**（`"¥78"`、`"¥100"`）。字符串比较下
    /// `"¥100" < "¥78"`（`'1' < '7'`）——100 元会排在 78 元前面。
    /// 换个币种、换个价格带立刻暴露。
    ///
    /// 订阅商品的用户预期是「先看便宜的周期，再看贵的」，因此这里按
    /// **订阅周期**排序：周期短（7 天 → 1 月 → 1 年）在前。
    ///
    /// 周期未知（非订阅商品）或相同时，用商品 ID 兜底保证顺序**确定**
    /// ——排序不稳定会让同一份商品列表每次渲染顺序不同。
    static func sortedByPeriod(_ products: [StoreProductDisplay]) -> [StoreProductDisplay] {
        products.sorted { lhs, rhs in
            let lhsDays = lhs.periodDays
            let rhsDays = rhs.periodDays

            // 周期已知的排在周期未知的前面。
            switch (lhsDays, rhsDays) {
            case let (l?, r?):
                if l != r { return l < r }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                break
            }

            // 兜底：按 ID 保证顺序确定。
            return lhs.id < rhs.id
        }
    }

    // MARK: - Grouping

    /// 商品所属的分组键。
    ///
    /// 优先用组 ID（唯一且稳定），其次组名，最后回退到占位符。
    public static func groupKey(for product: any StoreProductSource) -> String {
        if let groupID = product.subscriptionGroupID, !groupID.isEmpty {
            return groupID
        }

        if let groupName = product.subscriptionGroupName, !groupName.isEmpty {
            return groupName
        }

        return unknownGroupID
    }

    // MARK: - Period Parsing

    /// 从周期描述里解析周期长度。
    ///
    /// 机制层给出的格式是 `"<数值> <单位>"`（如 `"1 month"`）。
    /// 解析不出来时返回 `nil`——UI 此时不显示周期，而不是显示一个
    /// 编造的默认值。
    public static func periodValue(from description: String?) -> Int? {
        guard let description else { return nil }
        let parts = description.split(separator: " ")
        guard let first = parts.first else { return nil }
        return Int(first)
    }

    /// 从周期描述里解析周期单位。
    public static func periodUnit(from description: String?) -> StoreProductDisplay.PeriodUnit? {
        guard let description else { return nil }

        // 单位是最后一个词：`"1 month"` → `month`。
        let parts = description.split(separator: " ")
        guard let last = parts.last else { return nil }

        switch last.lowercased() {
        case "day", "days": return .day
        case "week", "weeks": return .week
        case "month", "months": return .month
        case "year", "years": return .year
        default: return nil
        }
    }

    // MARK: - Introductory Offer

    /// 构造试用优惠信息。
    ///
    /// 机制层只给出「有没有试用」这一个布尔量，没有试用周期与价格，
    /// 因此这里只能构造出**周期未知**的优惠信息。UI 拿到它时应退化为
    /// 「含试用优惠」这样不需要具体数字的表述，而不是编造一个天数。
    public static func introductoryOffer(
        from product: any StoreProductSource
    ) -> StoreProductDisplay.IntroductoryOffer? {
        guard product.hasTrialOffer else { return nil }

        return StoreProductDisplay.IntroductoryOffer(
            paymentMode: .unknown,
            periodValue: 0,
            periodUnit: .day
        )
    }
}
