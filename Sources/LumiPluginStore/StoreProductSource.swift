import Foundation
import ProviderStore

// MARK: - Store Product Source

/// 商品的**来源契约**：展示模型转换器只依赖这个协议，不依赖具体机制类型。
///
/// ## 为什么要有这一层协议
///
/// 机制层（`KitStoreKit`）的商品类型 `StoreKitProductInfo` 只能由
/// `StoreKit.Product` 构造——这意味着**任何想测试展示逻辑的代码都得
/// 真的去请求 App Store**，否则无从构造商品。
///
/// 这让展示层（周期单位怎么本地化、订阅组怎么聚合、档位怎么映射）
/// 完全无法单测，只能靠人肉点界面验证。
///
/// 把「商品提供了哪些字段」抽象成协议后：
///
/// - 转换器只依赖协议，测试可以用一个几行的假类型喂给它；
/// - 展示逻辑与 StoreKit 运行时彻底解耦。
///
/// ## 分层纪律
///
/// 本协议是**纯契约**：不 import `KitStoreKit`，也不 import `StoreKit`。
/// 机制层类型的 conformance 放在消费方（`PluginStore`）——那里本来就
/// 依赖机制层，放它不需要给本包新增依赖。
public protocol StoreProductSource: Sendable {
    /// 商品 ID。
    var id: String { get }

    /// 展示名称。
    var displayName: String { get }

    /// 本地化价格字符串。
    var displayPrice: String { get }

    /// 商品描述。
    var productDescription: String { get }

    /// 是否为订阅类商品。
    var isSubscriptionProduct: Bool { get }

    /// 订阅组展示名。
    var subscriptionGroupName: String? { get }

    /// 订阅组 ID。
    var subscriptionGroupID: String? { get }

    /// 订阅周期描述（如 `1 month`）。
    var subscriptionPeriodDescription: String? { get }

    /// 是否有试用优惠。
    var hasTrialOffer: Bool { get }
}
