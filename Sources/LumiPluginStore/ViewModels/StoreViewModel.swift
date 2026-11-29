import Foundation
import KitStoreKit
import OSLog
import ProviderStore
import SwiftUI

// MARK: - Store Product List State

/// 商品列表的呈现状态。
///
/// 商店页需要区分四种情况，**不能都退化成一句「加载中」**：
///
/// - `.loading`：正在拉取，界面还没有任何商品；
/// - `.error`：拉取失败，且此前没有拿到过任何商品；
/// - `.empty`：拉取成功，但商店没有返回任何商品；
/// - `.content`：有商品可展示。
///
/// ## 为什么「有错误但已有数据」不是独立状态
///
/// 刷新失败时**保留旧数据**并提示错误，比清空列表更符合用户预期：
/// 用户刚进页面看到列表，刷新时网络抖动，清空列表会让用户以为商品
/// 下架了。因此「有错误 + 有数据」仍然走 `.content`，错误以横幅形式
/// 叠加提示。
public enum StoreProductListState: Equatable {
    /// 正在加载（首次加载，尚无数据）。
    case loading
    /// 加载失败且无数据。
    case error
    /// 加载成功但无商品。
    case empty
    /// 有商品可展示。
    case content

    /// 根据加载状态推导呈现状态。
    ///
    /// - Parameters:
    ///   - isRefreshing: 是否正在加载。
    ///   - hasProducts: 是否已有商品。
    ///   - hasError: 是否存在错误。
    public static func resolve(
        isRefreshing: Bool,
        hasProducts: Bool,
        hasError: Bool
    ) -> StoreProductListState {
        if hasProducts { return .content }
        if isRefreshing { return .loading }
        if hasError { return .error }
        return .empty
    }
}

// MARK: - Store Load Policy

/// 加载代际策略：防止过期结果覆盖新结果。
///
/// ## 为什么需要代际
///
/// 商品加载是异步的，用户可以连续触发「重试」：第一次请求还没回来，
/// 第二次已经发出。如果不区分代际，两个响应会**互相覆盖**——
/// 后到的旧请求可能用旧数据盖掉新请求的结果。
///
/// 用一个递增的代际号给每次加载打标，响应回来时只接受「代际等于当前
/// 代际」的结果，晚到的旧结果被丢弃。
public enum StoreLoadPolicy {
    /// 是否应用本次加载的结果。
    ///
    /// - Parameters:
    ///   - currentGeneration: 当前代际号。
    ///   - resultGeneration: 结果所属的代际号。
    public static func shouldApplyResult(
        currentGeneration: Int,
        resultGeneration: Int
    ) -> Bool {
        resultGeneration == currentGeneration
    }
}

// MARK: - Store Purchased Products

/// 已购商品集合的推导。
///
/// ## 为什么不能用档位反推
///
/// 商品表里**多个商品映射到同一档位**（Kuzee 的 5 个订阅商品全部是
/// `.pro`）。若按「档位相等」反推已购，持有任一 Pro 权益的用户会把
/// **所有**订阅商品标记为已购——商品卡片因此渲染成不可点击的「已购买」，
/// 用户再也看不到年付 / 体验包的购买入口，付费后无法再升级。
///
/// 机制层的 `activeSubscriptionProductIDs` 才是「用户当前持有哪些商品」的
/// **确切答案**：它直接来自 StoreKit 交易，不经过档位这一层有损压缩。
enum StorePurchasedProducts {

    /// 由机制层的持有情况推导已购商品 ID 集合。
    ///
    /// - Parameter holding: 机制层的订阅持有情况。
    /// - Returns: 当前有效订阅商品 ID 集合。
    static func resolve(holding: StoreKitSubscriptionHolding) -> Set<String> {
        Set(holding.activeSubscriptionProductIDs)
    }
}

// MARK: - Store Restore State

/// 恢复购买的状态机。
public enum StoreRestoreState: Equatable {
    /// 尚未发起恢复。
    case idle
    /// 正在恢复。
    case restoring
    /// 恢复成功：**确实新增了权益**。
    case success
    /// 恢复失败。
    case failed
    /// 恢复完成，但**没有找到可恢复的购买**。
    ///
    /// `AppStore.sync()` 成功返回不代表恢复了任何东西——免费用户点
    /// 「恢复购买」同样会成功返回。若一律报「成功，已解锁全部功能」，
    /// 用户会得到一个与事实相反的结论（App Store 审核对此敏感）。
    case nothingFound
}

// MARK: - Store View Model

/// 商店设置页的状态容器。
///
/// ## 职责边界
///
/// 本类型只做三件事：
/// 1. **拉商品**（含加载代际与三态推导）；
/// 2. **发起购买 / 恢复购买**；
/// 3. **汇总当前权益**（订阅状态、到期时间、已购商品）。
///
/// 它不持有任何 UI 状态以外的东西，也不直接触碰 StoreKit 类型——
/// StoreKit 调用全部在共享机制层（`StoreKitService`）内串行执行。
///
/// ## 权益来源
///
/// 权益来自 `StoreEntitlementProvider`（内核注册的 `StoreEntitlementProviding`
/// 实现）。它监听交易更新，因此购买成功后**权益会自动刷新**，无需手动
/// 重新校准。视图模型订阅它的变更事件，把最新快照同步到本地状态。
@MainActor
public final class StoreViewModel: ObservableObject {

    // MARK: - Published State

    /// 订阅组（每个组内是互为替代品的商品档位）。
    @Published public private(set) var productGroups: [StoreProductGroup] = []

    /// 已购买的商品 ID 集合。
    ///
    /// 用于在商品卡片上标记「已购买」，避免用户重复购买同一档位。
    @Published public private(set) var purchasedProductIDs: Set<String> = []

    /// 是否正在加载商品。
    @Published public private(set) var isLoading = false

    /// 正在购买的商品 ID。
    @Published public private(set) var purchasingProductID: String?

    /// 恢复购买状态。
    @Published public private(set) var restoreState: StoreRestoreState = .idle

    /// 当前权益快照。
    @Published public private(set) var entitlement: StoreEntitlementSnapshot = .none

    /// 加载错误。
    ///
    /// 非 `nil` 时以横幅形式提示，但**不清空已有商品**。
    @Published public private(set) var loadError: Error?

    /// 购买错误。
    ///
    /// 与 `loadError` **分开**：购买失败不是「商品列表刷新失败」。若混用，
    /// UI 只会显示硬编码的「Refresh failed」横幅，而正文是购买错误
    ///（如 "App Store verification failed"）——用户会误以为商品下架。
    @Published public private(set) var purchaseError: Error?

    /// 恢复购买错误。
    @Published public private(set) var restoreError: Error?

    // MARK: - Dependencies

    /// 共享机制层实例。
    private let service: StoreKitService

    /// 权益 Provider（用于读取当前档位与已购商品）。
    private let entitlementProvider: StoreEntitlementProvider?

    /// 商品表：决定商品授予的档位。
    private let catalog: any StoreProductCatalog

    /// 占位样例商品：不展示、不可购买。
    private let placeholderProductIDs: Set<String>

    /// 权益变更监听句柄。
    private var entitlementHandle: (any StoreEntitlementObserverHandle)?

    /// 加载代际号。
    private var loadGeneration = 0

    // MARK: - Init

    /// 创建视图模型。
    ///
    /// - Parameters:
    ///   - service: 共享机制层实例。
    ///   - entitlementProvider: 权益 Provider；`nil` 时视为免费用户。
    ///   - catalog: 商品表。
    ///   - placeholderProductIDs: 占位样例商品 ID。
    public init(
        service: StoreKitService,
        entitlementProvider: StoreEntitlementProvider? = nil,
        catalog: any StoreProductCatalog,
        placeholderProductIDs: Set<String> = []
    ) {
        self.service = service
        self.entitlementProvider = entitlementProvider
        self.catalog = catalog
        self.placeholderProductIDs = placeholderProductIDs
        self.entitlement = entitlementProvider?.entitlement ?? .none

        // 订阅权益变更：购买成功后权益会自动刷新。
        //
        // 权益事件由机制层的交易监听触发，此时「已购商品集合」也会随之
        // 变化（用户买了新商品 / 订阅到期）。两者一起刷新，避免出现
        // 「权益已是 Pro 但商品卡片仍显示可购买」这类不一致。
        entitlementHandle = entitlementProvider?.addObserver { [weak self] event in
            guard case .tierChanged = event else { return }
            self?.refreshEntitlement()
            Task { @MainActor [weak self] in
                await self?.refreshPurchasedProducts()
            }
        }
    }

    /// 停止接收权益变更事件。
    ///
    /// Swift 6 的 `deinit` 是 nonisolated 的，访问非 `Sendable` 属性不合法，
    /// 因此由调用方显式调用。
    public func dispose() {
        entitlementHandle?.cancel()
        entitlementHandle = nil
    }

    // MARK: - Derived State

    /// 当前是否为付费用户（未过期的 Pro 及以上）。
    public var isPro: Bool {
        entitlement.isProOrHigher
    }

    /// 档位显示名。
    ///
    /// 用**生效档位**（`effectiveTier`）而不是原始档位（`tier`）：
    /// 原始档位不做过期判定，过期订阅会显示「Pro version」，而同一屏的
    /// 订阅状态却显示「Free」——两个结论自相矛盾。
    /// 生效档位过期即回落免费档，与订阅状态保持一致。
    public var tierDisplayName: String {
        switch entitlement.effectiveTier {
        case .pro:
            return storeLocalization.string("Pro")
        case .ultimate:
            return storeLocalization.string("Ultimate")
        case .none:
            return storeLocalization.string("Free")
        }
    }

    /// 权益到期时间。
    public var expiresAt: Date? {
        entitlement.expiresAt
    }

    /// 商品列表的呈现状态。
    public var listState: StoreProductListState {
        StoreProductListState.resolve(
            isRefreshing: isLoading,
            hasProducts: !productGroups.isEmpty,
            hasError: loadError != nil
        )
    }

    /// 所有商品（展平订阅组）。
    public var allProducts: [StoreProductDisplay] {
        productGroups.flatMap(\.products)
    }

    /// 某个商品是否已购买。
    public func isPurchased(_ productID: String) -> Bool {
        purchasedProductIDs.contains(productID)
    }

    // MARK: - Loading

    /// 加载商品列表。
    ///
    /// 失败时保留旧数据，只更新 `loadError`。
    public func loadProducts() async {
        loadGeneration += 1
        let generation = loadGeneration

        isLoading = true

        do {
            let products = try await service.fetchAllProducts()
            let purchased = await fetchPurchasedProductIDs()

            guard StoreLoadPolicy.shouldApplyResult(
                currentGeneration: loadGeneration,
                resultGeneration: generation
            ) else { return }

            productGroups = StoreProductDisplayMapper.groups(
                for: products,
                catalog: catalog,
                placeholderProductIDs: placeholderProductIDs
            )
            purchasedProductIDs = purchased
            loadError = nil
            isLoading = false
        } catch {
            guard StoreLoadPolicy.shouldApplyResult(
                currentGeneration: loadGeneration,
                resultGeneration: generation
            ) else { return }

            loadError = error
            isLoading = false
        }
    }

    /// 读取当前账户已购买的商品 ID 集合。
    ///
    /// 直接采用机制层的**确切持有商品 ID**（`activeSubscriptionProductIDs`），
    /// 不再用档位反推。
    ///
    /// ## 为什么不能用档位反推
    ///
    /// 商品表里多个商品映射到同一档位（Kuzee 的 5 个订阅商品全部是
    /// `.pro`）。按档位反推会让持有任一 Pro 权益的用户把所有订阅商品都
    /// 标记为「已购买」，商品卡片随之渲染成不可点击的「已购买」——
    /// 付费用户再也看不到年付 / 体验包的购买入口，无法升级。
    ///
    /// 机制层的持有列表直接来自 StoreKit 交易，是「用户当前持有哪些商品」
    /// 的精确答案，且它天然随交易监听更新，无需额外刷新。
    private func fetchPurchasedProductIDs() async -> Set<String> {
        let holding = await service.holding
        return StorePurchasedProducts.resolve(holding: holding)
    }

    /// 从权益 Provider 同步最新权益快照。
    private func refreshEntitlement() {
        entitlement = entitlementProvider?.entitlement ?? .none
    }

    /// 从机制层同步最新已购商品集合。
    private func refreshPurchasedProducts() async {
        purchasedProductIDs = await fetchPurchasedProductIDs()
    }

    /// 同步权益快照（供单测驱动）。
    ///
    /// 视图模型在生产路径上通过权益观察者自动同步；单测里直接调用它
    /// 可以在**不**依赖事件派发时序的前提下断言展示状态。
    func refreshEntitlementForTesting() {
        refreshEntitlement()
    }

    // MARK: - Purchase

    /// 购买指定商品。
    ///
    /// - Returns: 购买成功返回 `true`；用户取消或失败返回 `false`。
    @discardableResult
    public func purchase(_ productID: String) async -> Bool {
        guard purchasingProductID == nil else { return false }

        purchasingProductID = productID
        purchaseError = nil
        defer { purchasingProductID = nil }

        do {
            let summary = try await service.purchase(productID: productID)

            guard summary != nil else {
                // 用户取消：不视为失败，也不改变已购状态。
                return false
            }

            // 购买成功后主动做一次**全量校准**。
            //
            // 机制层的 `purchase` 内部走的是「单笔交易增量写入」路径，
            // 而该路径在 LumiStoreKit 修复前（issue #2 / PR #1）会用
            // 单笔交易**覆盖**整个持有集合：
            // - 已买一年期后再买月付，权益会从一年被改写成一个月；
            // - 同时持有 monthly + yearly 时，年付从集合里消失。
            //
            // 校准走的是聚合路径（从**全部**有效交易推出持有情况），
            // 结论是正确的。因此这里用校准来纠正增量路径的结论。
            //
            // PR #1 合并后，机制层的增量路径本身就是合并语义，
            // 这次校准退化为「确认」，开销可忽略。
            await service.calibrateFromCurrentEntitlements()

            // 从机制层重新读取持有情况，这样「已购买」标记与机制层的
            // 结论天然一致。
            purchasedProductIDs = await fetchPurchasedProductIDs()
            refreshEntitlement()

            return true
        } catch {
            // 购买错误走**独立通道**：写进 `loadError` 会让 UI 显示
            // 「Refresh failed」横幅，而正文是购买错误——用户会误以为商品下架。
            purchaseError = error
            return false
        }
    }

    // MARK: - Restore

    /// 恢复购买。
    ///
    /// 恢复走 `AppStore.sync()`：商店端的凭据重新推给本机，交易监听
    /// 随后收到这些交易并更新权益。
    ///
    /// ## 结果判定
    ///
    /// `AppStore.sync()` 成功返回**不代表恢复了任何东西**——免费用户点
    /// 「恢复购买」同样会成功返回。因此这里比较恢复前后的持有商品集合：
    /// 只有**真的新增了权益**才报「成功」，否则报「未找到可恢复的购买」。
    /// 否则用户会看到「已解锁全部功能」这种与事实相反的结论。
    public func restore() async {
        guard restoreState != .restoring else { return }

        restoreState = .restoring
        restoreError = nil

        let before = await fetchPurchasedProductIDs()

        do {
            try await service.restorePurchases()

            refreshEntitlement()
            let after = await fetchPurchasedProductIDs()
            purchasedProductIDs = after

            restoreState = after != before ? .success : .nothingFound

            // 恢复后重新拉一遍商品，拿到最新的商品缓存。
            await loadProducts()
        } catch {
            restoreError = error
            restoreState = .failed
        }
    }

    /// 重置恢复状态（供「重试」使用）。
    public func resetRestoreState() {
        restoreState = .idle
        restoreError = nil
    }
}
