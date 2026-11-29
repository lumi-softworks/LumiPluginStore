import Foundation
import KitStoreKit

// MARK: - Configured Entitlement Storage

/// 遵循 `StoreKitConfiguration` 的持久化 key 的权益存储实现。
///
/// ## 为什么需要它
///
/// 共享机制层的 `StoreKitConfiguration` 声明了三个配置项：
/// - `entitlementStorageKey`
/// - `lastCheckedAtStorageKey`
/// - `nonRenewingDuration`
///
/// 但机制层自带的 `UserDefaultsStoreKitEntitlementStorage` **不读**这两个
/// key——它用自己的默认 key（`"store.purchase"` / `"store.lastCheckedAt"`）。
/// 结果是：App 改配置里的 key 完全没效果，配置项成了**误导性假配置**。
///
/// 本实现补上这一环：key 由 App 注入，存储介质也可注入。
///
/// ## 与机制层默认实现的关系
///
/// 机制层的实现继续可用（它自己的 key 与默认值一致）；本实现解决的是
/// 「App 需要自定义 key 或存储介质」的场景。两者可以共存。
public final class ConfiguredStoreKitEntitlementStorage: StoreKitEntitlementStoring, @unchecked Sendable {

    private let defaults: UserDefaults
    private let entitlementKey: String
    private let lastCheckedAtKey: String

    /// 创建存储实现。
    ///
    /// - Parameters:
    ///   - defaults: 存储介质；默认 `UserDefaults.standard`。
    ///   - entitlementKey: 权益到期时间的 key。
    ///   - lastCheckedAtKey: 「上次校准时间」的 key。
    public init(
        defaults: UserDefaults = .standard,
        entitlementKey: String,
        lastCheckedAtKey: String
    ) {
        self.defaults = defaults
        self.entitlementKey = entitlementKey
        self.lastCheckedAtKey = lastCheckedAtKey
    }

    /// 按配置创建存储实现。
    ///
    /// - Parameters:
    ///   - configuration: 商店配置；从中读取两个 key。
    ///   - defaults: 存储介质。
    public convenience init(
        configuration: StoreKitConfiguration,
        defaults: UserDefaults = .standard
    ) {
        self.init(
            defaults: defaults,
            entitlementKey: configuration.entitlementStorageKey,
            lastCheckedAtKey: configuration.lastCheckedAtStorageKey
        )
    }

    public func loadExpiration() -> Date? {
        guard let data = defaults.data(forKey: entitlementKey) else { return nil }
        return try? JSONDecoder().decode(Date.self, from: data)
    }

    public func saveExpiration(_ date: Date) {
        guard let data = try? JSONEncoder().encode(date) else { return }
        defaults.set(data, forKey: entitlementKey)
    }

    public func clearExpiration() {
        defaults.removeObject(forKey: entitlementKey)
    }

    public func loadLastCheckedAt() -> Date? {
        let timestamp = defaults.double(forKey: lastCheckedAtKey)
        // double 的 0 值表示「从未写入」，不能当日期用。
        guard timestamp > 0 else { return nil }
        return Date(timeIntervalSince1970: timestamp)
    }

    public func saveLastCheckedAt(_ date: Date) {
        defaults.set(date.timeIntervalSince1970, forKey: lastCheckedAtKey)
    }
}
