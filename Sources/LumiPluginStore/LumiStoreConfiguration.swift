import Foundation
import KitStoreKit
import ProviderStore

// MARK: - 版本对比行

/// 权益矩阵的一行：同一功能在免费版与专业版的取值。
///
/// 文案由 App 提供（已本地化）——功能清单是产品语义，共享层不知道
/// 每个 App 卖的是什么。
public struct LumiStoreFeatureRow: Identifiable, Sendable, Equatable {

    /// 单元格内容。
    public enum Cell: Sendable, Equatable {
        /// 包含（对勾）。
        case check
        /// 文字取值（如「最多 10」「不限」）。
        case text(String)
        /// 不包含（破折号）。
        case none
    }

    public let id: String
    public let title: String
    public let free: Cell
    public let pro: Cell

    public init(id: String, title: String, free: Cell, pro: Cell) {
        self.id = id
        self.title = title
        self.free = free
        self.pro = pro
    }
}

// MARK: - 法律链接

/// 商店底部的法律链接。App Store 审核要求购买前可读。
public struct LumiStoreLegalLinks: Sendable, Equatable {
    public var privacyPolicyURL: URL?
    public var licenseAgreementURL: URL?

    public init(privacyPolicyURL: URL? = nil, licenseAgreementURL: URL? = nil) {
        self.privacyPolicyURL = privacyPolicyURL
        self.licenseAgreementURL = licenseAgreementURL
    }

    /// Coffic / Lumi 产品的默认地址。
    public static let coffic = LumiStoreLegalLinks(
        privacyPolicyURL: URL(string: "https://coffic.cn/privacy"),
        licenseAgreementURL: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
    )
}

// MARK: - 商店配置

/// 商店插件的装配参数：每个 App 用自己的商品表与产品文案挂载同一份商店。
public struct LumiStoreConfiguration: Sendable {

    // MARK: Identity

    /// 插件身份与元数据。
    public struct Identity: Sendable {
        public var pluginID: String
        public var pluginOrder: Int
        public var pluginName: String
        public var pluginDescription: String

        public init(
            pluginID: String,
            pluginOrder: Int = 40,
            pluginName: String,
            pluginDescription: String
        ) {
            self.pluginID = pluginID
            self.pluginOrder = pluginOrder
            self.pluginName = pluginName
            self.pluginDescription = pluginDescription
        }
    }

    // MARK: Settings Entry

    /// 设置页里的商店入口。
    public struct SettingsEntry: Sendable {
        public var id: String
        public var title: String
        public var systemImage: String
        public var order: Int

        public init(id: String = "store", title: String, systemImage: String = "cart", order: Int = 30) {
            self.id = id
            self.title = title
            self.systemImage = systemImage
            self.order = order
        }
    }

    // MARK: Commerce

    /// 商品表与机制层配置。
    public struct Commerce: Sendable {
        /// 商品 ID → 档位。
        public var catalog: any StoreProductCatalog
        /// 向 App Store 请求的商品 ID 清单。
        public var productIDs: [String]
        /// 占位样例商品（不展示、不计入权益）。
        public var placeholderProductIDs: Set<String>
        public var entitlementStorageKey: String
        public var lastCheckedAtStorageKey: String
        public var entitlementStorage: any StoreKitEntitlementStoring
        /// 非续订订阅缺失到期时间时的回退时长（秒）。
        public var nonRenewingDuration: TimeInterval

        public init(
            catalog: any StoreProductCatalog,
            productIDs: [String],
            placeholderProductIDs: Set<String> = [],
            entitlementStorageKey: String,
            lastCheckedAtStorageKey: String,
            entitlementStorage: (any StoreKitEntitlementStoring)? = nil,
            nonRenewingDuration: TimeInterval = StoreKitSubscriptionAggregator.nonRenewingFallbackDuration
        ) {
            self.catalog = catalog
            self.productIDs = productIDs
            self.placeholderProductIDs = placeholderProductIDs
            self.entitlementStorageKey = entitlementStorageKey
            self.lastCheckedAtStorageKey = lastCheckedAtStorageKey
            self.entitlementStorage = entitlementStorage ?? ConfiguredStoreKitEntitlementStorage(
                entitlementKey: entitlementStorageKey,
                lastCheckedAtKey: lastCheckedAtStorageKey
            )
            self.nonRenewingDuration = nonRenewingDuration
        }

        /// 机制层配置（按本结构的字段组装）。
        var storeKitConfiguration: StoreKitConfiguration {
            StoreKitConfiguration(
                productIDs: productIDs,
                entitlementStorageKey: entitlementStorageKey,
                lastCheckedAtStorageKey: lastCheckedAtStorageKey,
                entitlementStorage: entitlementStorage,
                nonRenewingDuration: nonRenewingDuration
            )
        }
    }

    // MARK: Presentation

    /// 页面呈现参数。
    public struct Presentation: Sendable {
        /// 权益矩阵的行。
        public var featureRows: [LumiStoreFeatureRow]
        public var legal: LumiStoreLegalLinks
        /// 是否挂载全局购买面板 overlay。
        public var mountPurchaseOverlay: Bool
        public var purchaseOverlayOrder: Int
        /// 系统无法直接打开订阅管理时的兜底地址。
        public var manageSubscriptionsURL: URL?

        public init(
            featureRows: [LumiStoreFeatureRow],
            legal: LumiStoreLegalLinks = .coffic,
            mountPurchaseOverlay: Bool = true,
            purchaseOverlayOrder: Int = 9_500,
            manageSubscriptionsURL: URL? = URL(string: "https://apps.apple.com/account/subscriptions")
        ) {
            self.featureRows = featureRows
            self.legal = legal
            self.mountPurchaseOverlay = mountPurchaseOverlay
            self.purchaseOverlayOrder = purchaseOverlayOrder
            self.manageSubscriptionsURL = manageSubscriptionsURL
        }
    }

    public var identity: Identity
    public var settingsEntry: SettingsEntry
    public var commerce: Commerce
    public var presentation: Presentation

    public init(
        identity: Identity,
        settingsEntry: SettingsEntry,
        commerce: Commerce,
        presentation: Presentation
    ) {
        self.identity = identity
        self.settingsEntry = settingsEntry
        self.commerce = commerce
        self.presentation = presentation
    }
}
