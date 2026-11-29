import Foundation
import ProviderStore

// MARK: - Store Product Display Model

/// 商店商品的**展示模型**：机制层商品 → UI 可直接渲染的中立描述。
///
/// ## 为什么需要这一层
///
/// `KitStoreKit` 的 `StoreKitProductInfo` 是**机制层**的产物：它贴着
/// StoreKit 的形状（`subscriptionPeriodDescription` 是一个拼好的字符串、
/// `hasIntroductoryOffer` 只是一个布尔量），直接拿去渲染会导致：
///
/// - **周期单位没有本地化**：`"1 month"` 是英文硬编码，中文界面里仍然是
///   英文，用户看到「¥18/1 month」这种半中半英的界面；
/// - **试用信息缺失**：只知道「有试用」，不知道「免费试用几天」「首期
///   付多少」，UI 只能退化成一个图标；
/// - **订阅组信息是散的**：组名与组 ID 分散在每个商品上，UI 需要自己
///   聚合，而不同页面聚合出的结果可能不一致。
///
/// 因此这里定义一份**展示模型**：它只包含 UI 真正需要的字段，且每个
/// 字段都已归一化（周期拆成数值 + 单位、试用拆成类型 + 周期 + 价格、
/// 订阅按组聚合）。UI 拿到的就是最终形态，不再做二次加工。
///
/// ## 分层纪律
///
/// 本类型属于商店展示层，依赖 `ProviderStore` 契约，
/// **不依赖 StoreKit 框架**——因此可以被单测直接构造，也可以在没有
/// StoreKit 的环境下编译。
public struct StoreProductDisplay: Identifiable, Sendable, Equatable {

    // MARK: - Subscription Period

    /// 订阅周期单位。
    ///
    /// 用枚举而不是字符串，是为了让 UI 可以在渲染前做本地化：
    /// `case .month` → 「月」/「month」/「個月」。
    public enum PeriodUnit: String, Sendable, Equatable, CaseIterable {
        /// 天。
        case day
        /// 周。
        case week
        /// 月。
        case month
        /// 年。
        case year

        /// 单位的中文名（简体）。
        public var simplifiedChinese: String {
            switch self {
            case .day: return "天"
            case .week: return "周"
            case .month: return "个月"
            case .year: return "年"
            }
        }

        /// 单位的繁体中文名。
        public var traditionalChinese: String {
            switch self {
            case .day: return "天"
            case .week: return "週"
            case .month: return "個月"
            case .year: return "年"
            }
        }

        /// 单位的英文名。
        public var english: String {
            switch self {
            case .day: return "day"
            case .week: return "week"
            case .month: return "month"
            case .year: return "year"
            }
        }

        /// 按当前系统语言返回周期单位名。
        ///
        /// - Parameter locale: 目标语言；默认跟随系统。
        public func localizedName(locale: Locale = .current) -> String {
            switch locale.language.languageCode?.identifier {
            case "zh":
                let identifier = locale.identifier.lowercased()
                if identifier.contains("hant") || identifier.contains("tw") || identifier.contains("hk") {
                    return traditionalChinese
                }
                return simplifiedChinese
            default:
                return english
            }
        }

        /// 周期长度是否为复数（英文语境需要）。
        public func requiresPlural(for value: Int) -> Bool {
            value > 1
        }
    }

    // MARK: - Introductory Offer

    /// 试用优惠的付费模式。
    public enum IntroductoryOfferPaymentMode: String, Sendable, Equatable {
        /// 免费试用。
        case freeTrial
        /// 按期付费。
        case payAsYouGo
        /// 一次性预付。
        case payUpFront
        /// 未知模式。
        case unknown
    }

    /// 试用优惠信息。
    public struct IntroductoryOffer: Sendable, Equatable {
        /// 付费模式。
        public let paymentMode: IntroductoryOfferPaymentMode

        /// 优惠周期数值。
        public let periodValue: Int

        /// 优惠周期单位。
        public let periodUnit: PeriodUnit

        /// 首期价格（仅付费试用有意义）。
        public let displayPrice: String?

        public init(
            paymentMode: IntroductoryOfferPaymentMode,
            periodValue: Int,
            periodUnit: PeriodUnit,
            displayPrice: String? = nil
        ) {
            self.paymentMode = paymentMode
            self.periodValue = periodValue
            self.periodUnit = periodUnit
            self.displayPrice = displayPrice
        }

        /// 是否为免费试用。
        public var isFreeTrial: Bool {
            paymentMode == .freeTrial
        }
    }

    // MARK: - Properties

    /// 商品 ID。
    public let id: String

    /// 展示名称。
    public let displayName: String

    /// 本地化价格字符串。
    public let displayPrice: String

    /// 商品描述。
    public let productDescription: String

    /// 该商品对应的订阅档位；不授予权益时为 `.none`。
    public let tier: StoreTier

    /// 是否为订阅类商品。
    public let isSubscription: Bool

    /// 订阅周期长度（非订阅商品为 `nil`）。
    public let subscriptionPeriodValue: Int?

    /// 订阅周期单位（非订阅商品为 `nil`）。
    public let subscriptionPeriodUnit: PeriodUnit?

    /// 试用优惠（非订阅商品或无试用时为 `nil`）。
    public let introductoryOffer: IntroductoryOffer?

    public init(
        id: String,
        displayName: String,
        displayPrice: String,
        productDescription: String = "",
        tier: StoreTier = .none,
        isSubscription: Bool = false,
        subscriptionPeriodValue: Int? = nil,
        subscriptionPeriodUnit: PeriodUnit? = nil,
        introductoryOffer: IntroductoryOffer? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.displayPrice = displayPrice
        self.productDescription = productDescription
        self.tier = tier
        self.isSubscription = isSubscription
        self.subscriptionPeriodValue = subscriptionPeriodValue
        self.subscriptionPeriodUnit = subscriptionPeriodUnit
        self.introductoryOffer = introductoryOffer
    }

    /// 该商品是否授予付费权益。
    public var grantsEntitlement: Bool { tier > .none }

    /// 订阅周期折算成天数（用于跨周期排序）。
    ///
    /// ## 为什么需要
    ///
    /// 商品排序不能按 `displayPrice`（本地化字符串）比较——`"¥100" < "¥78"`
    /// 会把贵的排前面。但直接比较「月 vs 年」也无法排序，必须先折算成
    /// 同一个量纲。
    ///
    /// 月按 30 天、年按 365 天折算：两者的近似误差（3%、0.7%）远小于
    /// 订阅周期之间的量级差（7 天 vs 30 天 vs 365 天），不影响排序结果。
    ///
    /// 非订阅商品或周期未知时返回 `nil`。
    public var periodDays: Int? {
        guard let value = subscriptionPeriodValue,
              let unit = subscriptionPeriodUnit else { return nil }

        switch unit {
        case .day:
            return value
        case .week:
            return value * 7
        case .month:
            return value * 30
        case .year:
            return value * 365
        }
    }

    /// 周期长度的本地化描述（如「1 个月」「3 个月」）。
    ///
    /// - Parameter locale: 目标语言；默认跟随系统。
    public func localizedPeriodDescription(locale: Locale = .current) -> String? {
        guard let value = subscriptionPeriodValue,
              let unit = subscriptionPeriodUnit else { return nil }

        let unitName = unit.localizedName(locale: locale)
        let language = locale.language.languageCode?.identifier ?? "en"

        if language == "zh" {
            // 中文语境不需要复数，也没有空格。
            return "\(value)\(unitName)"
        }

        if unit.requiresPlural(for: value) {
            return "\(value) \(unitName)s"
        }

        return "\(value) \(unitName)"
    }
}

// MARK: - Store Product Group

/// 订阅组：同一组内的商品互为替代品（用户同一时间只能持有其中一个）。
///
/// 商店后台的「订阅组」是 App Store 的原生概念：同一组内的商品共享
/// 订阅状态，用户从月付升级到年付时是在**同一组内切换**，而不是
/// 新增一份订阅。
///
/// 因此 UI 必须按组展示：把组内的商品并排列出，让用户看清「月付 /
/// 年付」是同一个订阅的不同档位，而不是两个独立商品。
public struct StoreProductGroup: Identifiable, Sendable, Equatable {

    /// 订阅组标识。
    ///
    /// 优先取 StoreKit 的组 ID；缺失时回退为组名；再缺失时回退为
    /// 一个稳定的占位符（保证分组始终成立，不会有「孤儿商品」）。
    public let id: String

    /// 订阅组展示名。
    public let name: String

    /// 组内商品（按价格从低到高）。
    public let products: [StoreProductDisplay]

    public init(id: String, name: String, products: [StoreProductDisplay]) {
        self.id = id
        self.name = name
        self.products = products
    }

    /// 组内商品数量。
    public var count: Int { products.count }
}
