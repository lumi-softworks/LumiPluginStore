# LumiPluginStore

Lumi 体系共享的商店插件：设置页、购买面板、权益能力与商品展示模型。

## 分层

- `ProviderStore`（[LumiProviders](https://github.com/lumi-softworks/LumiProviders)）：契约（档位、权益快照、能力协议）。
- `KitStoreKit`（[LumiStoreKit](https://github.com/lumi-softworks/LumiStoreKit)）：机制（交易监听、校准、商品拉取、购买、恢复）。
- `LumiPluginStore`（本包）：功能与 UI。

App 只提供一份 `LumiStoreConfiguration`：商品表、商品 ID 清单、功能清单、
法律链接与插件身份；其余逻辑全部共享。

## 接入

```swift
import LumiPluginStore
import ProviderStore

let configuration = LumiStoreConfiguration(
    identity: .init(
        pluginID: "com.example.app.plugin.store",
        pluginName: "Store",
        pluginDescription: "In-App purchases and subscriptions"
    ),
    settingsEntry: .init(title: "Store"),
    commerce: .init(
        catalog: MyStoreCatalog.shared,
        productIDs: MyStoreCatalog.shared.subscriptionProductIds,
        entitlementStorageKey: "store.purchase",
        lastCheckedAtStorageKey: "store.lastCheckedAt"
    ),
    presentation: .init(
        featureRows: [
            .init(id: "sync", title: "Multi-device sync", free: .none, pro: .check),
        ],
        legal: .coffic
    )
)

plugins.append(LumiStorePlugin(configuration: configuration))
```

插件启动后会注册 `StoreEntitlementProviding` 与 `StorePurchasePresenting`，
向设置页贡献商店入口，并按配置挂载全局购买面板 overlay。

需要把旧契约桥接到本插件的 App，可通过 `LumiStorePlugin.storeViewModel`
与 `sharedEntitlementProvider` 复用同一份状态与权益源。

## 要求

- macOS 14+ / iOS 17+ / visionOS 1+
- Swift 6
- LumiStoreKit 1.0.4+（修复了 `nonRenewingDuration` 未生效的问题）
