import Foundation
import KernelCore
import KitStoreKit
import LumiLoggingKit
import OSLog
import ProviderRootView
import ProviderSettingView
import ProviderStore
import SwiftUI

// MARK: - 商店插件

/// Lumi 体系的商店插件：订阅能力的唯一生产者。
///
/// 各 App 在工厂里用自己的一份 `LumiStoreConfiguration` 挂载它——商品表、
/// 功能清单、法律链接与插件身份都由配置注入，插件本身不含任何 App 专属
/// 语义。
///
/// 生命周期：
/// - `onBoot`：装配机制层、权益 Provider 与状态容器，注册
///   `StoreEntitlementProviding` / `StorePurchasePresenting`，向设置页
///   贡献商店入口，并按配置挂载购买面板 overlay；
/// - `onEnable`：重新启用时重新装配（内核会撤回共享贡献，但插件实例仍在）；
/// - `onDisable`：停止交易监听；
/// - `onShutdown`：撤回全部贡献并释放运行时资源。
///
/// 线程：`@MainActor`；StoreKit 调用在共享机制层（actor）内串行执行。
@MainActor
public final class LumiStorePlugin: SuperPlugin, SuperLog {

    public let id: String
    public let order: Int
    public let metadata: PluginMetadata

    nonisolated static let logger = Logger(
        subsystem: "com.coffic.lumi",
        category: "plugin.store"
    )

    private let configuration: LumiStoreConfiguration

    /// 权益能力实现。
    private var entitlementProvider: StoreEntitlementProvider?

    /// 权益中继（机制层 → Provider 的单向桥）。
    private var entitlementRelay: StoreEntitlementRelay?

    /// 共享机制层实例：插件级共享，保证商品缓存与权益缓存一致。
    private var storeService: StoreKitService?

    /// 商店状态容器：设置页与购买面板共用同一份。
    private var viewModel: StoreViewModel?

    /// 购买面板呈现状态机。
    private var purchasePresentation: StorePurchasePresentation?

    /// 创建商店插件。
    ///
    /// - Parameter configuration: 商店装配参数（App 提供）。
    public init(configuration: LumiStoreConfiguration) {
        self.configuration = configuration
        self.id = configuration.identity.pluginID
        self.order = configuration.identity.pluginOrder
        self.metadata = PluginMetadata(
            id: configuration.identity.pluginID,
            name: configuration.identity.pluginName,
            description: configuration.identity.pluginDescription,
            category: .system,
            stage: .stable,
            policy: .alwaysOn,
            permissions: []
        )
    }

    // MARK: - 供 App 适配层使用的共享状态

    /// 商店状态容器：供 App 的旧契约适配层复用（商品、购买、恢复、权益）。
    public var storeViewModel: StoreViewModel? { viewModel }

    /// 权益 Provider：供 App 适配层直接观察权益变更。
    public var sharedEntitlementProvider: StoreEntitlementProvider? { entitlementProvider }

    /// 商店配置。
    public var storeConfiguration: LumiStoreConfiguration { configuration }

    // MARK: - SuperPlugin

    public func onBoot(kernel: KernelCoreContainer) throws {
        installStore(kernel: kernel)
    }

    /// 运行时重新启用：重新装配商店能力。
    ///
    /// 内核在 `onDisable` 后会撤回该插件登记的共享贡献（设置入口、overlay），
    /// 但插件实例、机制层与 Provider 仍然存活。若这里直接返回，用户禁用
    /// 再启用商店后会看到：入口消失、购买面板不再出现、权益无法解析。
    public func onEnable(kernel: KernelCoreContainer) async throws {
        installStore(kernel: kernel)
    }

    /// 运行时禁用：停止交易监听，撤回共享贡献。
    public func onDisable(kernel: KernelCoreContainer) async throws {
        await entitlementProvider?.stopListening()
    }

    public func onShutdown(kernel: KernelCoreContainer) throws {
        kernel.resolveProvider((any SettingViewProviding).self)?
            .removeEntries(ids: [configuration.settingsEntry.id])
        kernel.resolveProvider((any RootViewProviding).self)?
            .removeOverlays(ids: [overlayID])
        kernel.unregisterProvider((any StoreEntitlementProviding).self)
        kernel.unregisterProvider((any StorePurchasePresenting).self)

        // 先捕获局部常量再放进 Task：闭包捕获 `self` 时属性可能已被置为 nil，
        // `shutdown()` 就永远不会执行 → StoreKit 交易监听任务泄漏。
        let provider = entitlementProvider
        Task { await provider?.shutdown() }

        entitlementProvider = nil
        entitlementRelay = nil
        storeService = nil
        viewModel?.dispose()
        viewModel = nil
        purchasePresentation = nil
    }

    // MARK: - Assembly

    private var overlayID: String {
        "\(configuration.identity.pluginID).purchase-overlay"
    }

    /// 装配商店能力（幂等）。
    ///
    /// 幂等的判定依据是**内核里是否已注册**，而不是「插件实例是否已创建」：
    /// 后者会在「禁用后再启用」的场景下出错——实例还在，但内核已撤回贡献，
    /// 此时直接返回会让商店彻底消失。
    private func installStore(kernel: KernelCoreContainer) {
        let alreadyRegistered = kernel.isProviderRegistered((any StoreEntitlementProviding).self)
            && kernel.isProviderRegistered((any StorePurchasePresenting).self)

        if alreadyRegistered {
            if let provider = entitlementProvider {
                Task { await provider.start() }
            }
            return
        }

        let presentation = StorePurchasePresentation()
        let relay = StoreEntitlementRelay()
        entitlementRelay = relay

        let catalog = configuration.commerce.catalog
        let service = StoreKitService(
            configuration: configuration.commerce.storeKitConfiguration,
            onEntitlementChanged: { holding in
                // 机制层结论 → 权益快照：档位映射由 App 的商品表决定。
                let snapshot = catalog.entitlement(
                    activeProductIDs: holding.activeSubscriptionProductIDs,
                    latestExpiration: holding.latestExpiration
                )
                relay.receive(snapshot)
            }
        )
        storeService = service

        let provider = StoreEntitlementProvider(service: service)
        provider.connect(relay)
        entitlementProvider = provider
        purchasePresentation = presentation

        let viewModel = StoreViewModel(
            service: service,
            entitlementProvider: provider,
            catalog: catalog,
            placeholderProductIDs: configuration.commerce.placeholderProductIDs
        )
        self.viewModel = viewModel

        registerProviders(kernel: kernel, presentation: presentation)
        registerSettingsEntry(kernel: kernel, viewModel: viewModel)
        registerPurchaseOverlay(kernel: kernel, presentation: presentation, viewModel: viewModel)

        Task {
            await provider.start()
        }
    }

    private func registerProviders(
        kernel: KernelCoreContainer,
        presentation: StorePurchasePresentation
    ) {
        if let provider = entitlementProvider {
            do {
                try kernel.registerProvider((any StoreEntitlementProviding).self, provider)
            } catch {
                Self.logger.error("\(Self.t)Failed to register StoreEntitlementProviding: \(error.localizedDescription)")
            }
        }

        let presenter = StorePurchasePresentingProvider(presentation: presentation)
        do {
            try kernel.registerProvider((any StorePurchasePresenting).self, presenter)
        } catch {
            Self.logger.error("\(Self.t)Failed to register StorePurchasePresenting: \(error.localizedDescription)")
        }
    }

    private func registerSettingsEntry(kernel: KernelCoreContainer, viewModel: StoreViewModel) {
        let entry = configuration.settingsEntry
        let configuration = self.configuration
        kernel.resolveProvider((any SettingViewProviding).self)?.addEntries([
            SettingEntryItem(
                id: entry.id,
                title: entry.title,
                systemImage: entry.systemImage,
                order: entry.order
            ) {
                StoreSettingsView(viewModel: viewModel, configuration: configuration)
            },
        ])
    }

    /// 注册根视图的购买面板 overlay。
    ///
    /// 购买面板必须作为主体层传入：写成 `.overlay(content)` 会让整个应用根视图
    /// 变成「空视图的覆盖层」，主窗口就什么都不剩。
    private func registerPurchaseOverlay(
        kernel: KernelCoreContainer,
        presentation: StorePurchasePresentation,
        viewModel: StoreViewModel
    ) {
        guard configuration.presentation.mountPurchaseOverlay,
              let root = kernel.resolveProvider((any RootViewProviding).self) else { return }

        let configuration = self.configuration
        root.addOverlays([
            RootOverlayItem(id: overlayID, order: configuration.presentation.purchaseOverlayOrder) { content in
                StorePurchaseOverlay(
                    presentation: presentation,
                    viewModel: viewModel,
                    configuration: configuration
                ) {
                    content
                }
            }
        ])
    }
}
