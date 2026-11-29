import Foundation
import KitStoreKit
import Testing
@testable import LumiPluginStore

// MARK: - Configured Storage Tests

/// 配置驱动的权益存储测试。
///
/// ## 为什么这组测试最重要
///
/// 共享机制层的 `StoreKitConfiguration` 声明了 `entitlementStorageKey` 与
/// `lastCheckedAtStorageKey`，但机制层自带的存储实现**不读**它们——
/// 它用自己的默认 key。改配置完全没效果，配置项成了**误导性假配置**。
///
/// 本组测试锁定「配置里的 key 真正生效」。
@Suite("配置驱动的权益存储")
struct ConfiguredStoreKitEntitlementStorageTests {

    /// 独立命名的 `UserDefaults` 套件，避免污染全局与其它测试。
    private func makeDefaults() -> UserDefaults {
        let suiteName = "test.store.storage.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    /// 写入的到期时间用**配置的 key** 读回。
    @Test
    func usesConfiguredEntitlementKey() {
        let defaults = makeDefaults()
        let storage = ConfiguredStoreKitEntitlementStorage(
            defaults: defaults,
            entitlementKey: "custom.entitlement.key",
            lastCheckedAtKey: "custom.lastChecked.key"
        )

        let date = Date(timeIntervalSince1970: 1_700_000_000)
        storage.saveExpiration(date)

        // 数据的確实写在了配置的 key 下。
        #expect(defaults.data(forKey: "custom.entitlement.key") != nil)
        // 默认 key 下**没有**数据。
        #expect(defaults.data(forKey: "store.purchase") == nil)
        // 读回一致。
        #expect(storage.loadExpiration() == date)
    }

    /// 「上次校准时间」也用配置的 key。
    @Test
    func usesConfiguredLastCheckedAtKey() {
        let defaults = makeDefaults()
        let storage = ConfiguredStoreKitEntitlementStorage(
            defaults: defaults,
            entitlementKey: "custom.entitlement.key",
            lastCheckedAtKey: "custom.lastChecked.key"
        )

        let date = Date(timeIntervalSince1970: 1_700_000_500)
        storage.saveLastCheckedAt(date)

        #expect(defaults.double(forKey: "custom.lastChecked.key") > 0)
        #expect(defaults.double(forKey: "store.lastCheckedAt") == 0)
        #expect(storage.loadLastCheckedAt() == date)
    }

    /// 清除只影响配置的 key。
    @Test
    func clearOnlyAffectsConfiguredKey() {
        let defaults = makeDefaults()
        let storage = ConfiguredStoreKitEntitlementStorage(
            defaults: defaults,
            entitlementKey: "custom.entitlement.key",
            lastCheckedAtKey: "custom.lastChecked.key"
        )

        storage.saveExpiration(Date())
        storage.clearExpiration()

        #expect(storage.loadExpiration() == nil)
    }

    /// 从配置构造：key 真的取自配置。
    @Test
    func initFromConfigurationReadsKeys() {
        let defaults = makeDefaults()
        let configuration = StoreKitConfiguration(
            productIDs: ["com.example.pro"],
            entitlementStorageKey: "cfg.entitlement",
            lastCheckedAtStorageKey: "cfg.lastChecked",
            entitlementStorage: ConfiguredStoreKitEntitlementStorage(
                defaults: defaults,
                entitlementKey: "cfg.entitlement",
                lastCheckedAtKey: "cfg.lastChecked"
            )
        )

        let storage = ConfiguredStoreKitEntitlementStorage(
            configuration: configuration,
            defaults: defaults
        )

        storage.saveExpiration(Date(timeIntervalSince1970: 1_700_000_000))

        #expect(defaults.data(forKey: "cfg.entitlement") != nil)
        #expect(defaults.data(forKey: "store.purchase") == nil)
    }

    /// 未写入时读不到到期时间与校准时间。
    @Test
    func emptyStorageReadsNil() {
        let storage = ConfiguredStoreKitEntitlementStorage(
            defaults: makeDefaults(),
            entitlementKey: "custom.entitlement.key",
            lastCheckedAtKey: "custom.lastChecked.key"
        )

        #expect(storage.loadExpiration() == nil)
        #expect(storage.loadLastCheckedAt() == nil)
    }
}
