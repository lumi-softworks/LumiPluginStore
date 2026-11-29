import Foundation
import KitStoreKit
import ProviderStore

/// 让机制层商品类型满足展示层的来源契约。
///
/// 机制层的商品类型已用存储属性提供了大部分字段，这里只补两个派生字段：
/// 「是否订阅类」与「是否有试用」。
extension StoreKitProductInfo: StoreProductSource {
    public var isSubscriptionProduct: Bool {
        kind.isSubscription
    }

    public var hasTrialOffer: Bool {
        hasIntroductoryOffer
    }
}
