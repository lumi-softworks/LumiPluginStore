import Foundation
import KitStoreKit
import OSLog
import ProviderStore
import SwiftUI

// MARK: - Store Entitlement Relay

/// 权益中继：机制层回调与 Provider 之间的单向桥。
///
/// ## 为什么需要它
///
/// 机制层（`StoreKitService`）持有交易监听，只能通过**构造时注入**的
/// 回调把结论送出来；而 Provider 必须**先存在**才能接收这些结论。
/// 这是一个先有鸡还是先有蛋的循环：
///
/// - 若 Provider 创建机制层，闭包捕获 `self` 会形成引用环；
/// - 若机制层先创建，Provider 拿到它时回调已经注错地方。
///
/// 中继把这条链路显式拆成两段：机制层 → 中继 → Provider。装配时只需
/// 两步接线，环也不存在（中继对 Provider 持有弱引用）。
///
/// ## 这条链路断了会怎样
///
/// 机制层是**唯一**知道「用户买了什么」的地方。若回调没接上，权益快照
/// 永远停在「免费档」——界面会一直显示 Free version，即使用户已经付费。
/// 因此它是**必须显式接线**的链路，不能靠约定。
@MainActor
final class StoreEntitlementRelay {

    /// 结论的接收方（Provider）。
    ///
    /// 持有**弱引用**：Provider 持有机制层，机制层持有回调，回调持有中继，
    /// 中继再强持有 Provider 就成环了。弱引用让这条链路在 Provider
    /// 被释放后自然断开。
    private weak var receiver: StoreEntitlementProvider?

    /// 接收机制层送来的权益结论。
    func receive(_ snapshot: StoreEntitlementSnapshot) {
        receiver?.apply(snapshot)
    }

    /// 连接接收方（Provider）。
    ///
    /// - Parameter receiver: 接收权益结论的 Provider。
    func connect(_ receiver: StoreEntitlementProvider) {
        self.receiver = receiver
    }
}

// MARK: - Store Entitlement Provider

/// Kuzee 的订阅权益能力实现。
///
/// ## 分层
///
/// - **机制**（交易监听、权益校准、商品拉取、购买、恢复）由共享的
///   `KitStoreKit`（`StoreKitService`）提供；
/// - **语义**（哪个商品对应什么档位）由 `KuzeeStoreCatalog` 决定；
/// - 本类型只做一件事：把机制结论翻译成共享契约的权益快照，并对外派发变更。
///
/// 权益快照是唯一真值，档位由它派生——过期即免费，两份结论不会打架。
@MainActor
public final class StoreEntitlementProvider: StoreEntitlementProviding {

    /// 共享机制层实例。
    private let service: StoreKitService

    /// 当前权益快照。
    private var snapshot: StoreEntitlementSnapshot

    /// 权益变更观察者。
    ///
    /// 用**有序数组**而不是字典：派发顺序必须确定，否则多个观察者
    /// 收到事件的先后会随字典哈希序漂移，跨机器/跨运行的测试结果不稳定。
    private var observers: [(token: UUID, callback: (StoreEntitlementEvent) -> Void)] = []

    /// 上一次派发出去的档位，用于去重。
    ///
    /// 初始化为「当前档位」而不是 `.none`：Provider 构造时权益可能已经是 Pro，
    /// 此时不应因为「第一次读到 Pro」就当成一次变化派发。
    private var lastPublishedTier: StoreTier

    /// 上一次派发出去的到期时间，用于去重。
    ///
    /// 到期时间也必须参与去重判定：自动续订后档位不变、只有到期时间变了，
    /// 此时设置页的「到期时间」需要刷新，否则会一直停在旧值。
    private var lastPublishedExpiration: Date?

    /// 到期降级检查任务。
    ///
    /// App 常驻期间订阅自然过期时，机制层不会产生任何事件（没有新交易），
    /// 权益就会永远停在 `.pro`。这个任务在到期时刻把档位降回免费档。
    private var expirationTask: Task<Void, Never>?

    /// - Parameter service: 共享机制层实例。
    public init(service: StoreKitService) {
        self.service = service

        let initial = StoreEntitlementSnapshot(
            tier: .none,
            expiresAt: nil
        )
        self.snapshot = initial
        self.lastPublishedTier = initial.effectiveTier
    }

    // MARK: - StoreEntitlementProviding

    /// 权益快照是唯一真值；`tier` 由共享契约的默认实现派生。
    public var entitlement: StoreEntitlementSnapshot {
        snapshot
    }

    /// 当前是否为付费用户（未过期的 Pro 及以上）。
    ///
    /// 这是**判定权益时唯一该用的属性**：过期订阅等价于免费档，
    /// 而不是「曾经买过」。
    public var isProTier: Bool {
        entitlement.isProOrHigher
    }

    @discardableResult
    public func addObserver(
        _ callback: @escaping (StoreEntitlementEvent) -> Void
    ) -> any StoreEntitlementObserverHandle {
        let token = UUID()
        observers.append((token: token, callback: callback))
        return StoreEntitlementObserverHandleBox { [weak self] in
            self?.observers.removeAll { $0.token == token }
        }
    }

    // MARK: - Lifecycle

    /// 启动交易监听与初始权益校准。
    public func start() async {
        await service.bootstrap()
    }

    /// 停止监听交易更新。
    ///
    /// 显式清理而非 `deinit`：Swift 6 的 `deinit` 是 nonisolated 的，
    /// 访问非 `Sendable` 属性不合法。Provider 生命周期由插件入口管理。
    ///
    /// 与 `shutdown()` 的区别：这里**保留观察者**，因此插件被禁用后重新
    /// 启用时，视图模型已注册的监听句柄仍然有效。
    public func stopListening() async {
        expirationTask?.cancel()
        expirationTask = nil
        await service.stopTransactionListener()
    }

    /// 完全关闭：停止监听并断开所有观察者。
    ///
    /// 插件卸载时调用。此后 Provider 不再可用。
    public func shutdown() async {
        await stopListening()
        observers.removeAll()
    }

    // MARK: - Entitlement Updates

    /// 把机制层结论接入本 Provider。
    ///
    /// 装配时必须调用一次，否则权益永远停在免费档。
    ///
    /// - Parameter relay: 权益中继。
    func connect(_ relay: StoreEntitlementRelay) {
        relay.connect(self)
    }

    /// 应用新的权益快照并派发变更。
    ///
    /// 这是**唯一**能把机制层结论写进快照的入口：中继把结论送进来，
    /// Provider 翻译成共享契约的快照后再派发给观察者。
    ///
    /// ## 派发条件：档位**或**到期时间变化
    ///
    /// 只比较档位是不够的：自动续订后档位仍是 `.pro`，只有到期时间变了。
    /// 若不派发事件，设置页的「到期时间」会永远停在旧值。
    ///
    /// ## 自然过期的降级
    ///
    /// App 常驻期间订阅到期时，机制层**不会**产生任何事件（没有新交易），
    /// 权益就会永远停在 `.pro`。因此这里在到期时刻安排一次降级检查，
    /// 到点后把档位降回免费档并派发事件。
    func apply(_ newSnapshot: StoreEntitlementSnapshot) {
        snapshot = newSnapshot

        scheduleExpirationCheck(for: newSnapshot)

        let current = newSnapshot.effectiveTier
        let expiration = newSnapshot.expiresAt

        // 档位与到期时间都没变：没有新结论，不派发。
        guard current != lastPublishedTier || expiration != lastPublishedExpiration else { return }

        lastPublishedTier = current
        lastPublishedExpiration = expiration

        // 按注册顺序派发：顺序必须确定，不能随字典哈希序漂移。
        for observer in observers {
            observer.callback(.tierChanged(current))
        }
    }

    /// 在到期时刻安排一次降级检查。
    ///
    /// 订阅到期时没有新交易，机制层不会发事件——权益若不主动降级就会永远
    /// 停在付费档。这里挂一个定时任务，到点后把快照降为过期状态。
    private func scheduleExpirationCheck(for newSnapshot: StoreEntitlementSnapshot) {
        expirationTask?.cancel()
        expirationTask = nil

        guard let expiration = newSnapshot.expiresAt,
              newSnapshot.tier > .none else { return }

        // 留一点余量，到期后再等一小会儿，确保时钟已过到期时刻。
        let delay = expiration.timeIntervalSinceNow + 1
        guard delay > 0 else { return }

        expirationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            await self?.handleExpiration()
        }
    }

    /// 订阅自然到期：把权益降级为免费档并派发事件。
    private func handleExpiration() async {
        expirationTask = nil

        guard let expiration = snapshot.expiresAt else { return }

        // 还没真正到期（续订后到期时间被推迟了）：重新安排检查。
        guard expiration.timeIntervalSinceNow <= 0 else {
            scheduleExpirationCheck(for: snapshot)
            return
        }

        // 降级：原始档位保留（用于展示「曾购买过」），生效档位落到免费档。
        let expired = StoreEntitlementSnapshot(tier: snapshot.tier, expiresAt: expiration)
        apply(expired)
    }
}

// MARK: - Handle

/// 权益监听句柄实现：取消即从观察者表里摘除。
@MainActor
private final class StoreEntitlementObserverHandleBox: StoreEntitlementObserverHandle {
    private var cancelAction: (() -> Void)?

    init(cancelAction: @escaping () -> Void) {
        self.cancelAction = cancelAction
    }

    func cancel() {
        cancelAction?()
        cancelAction = nil
    }
}
