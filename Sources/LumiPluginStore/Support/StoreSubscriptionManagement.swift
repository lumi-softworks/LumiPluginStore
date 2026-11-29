import Foundation
import StoreKit

#if os(macOS)
import AppKit
#else
import UIKit
#endif

// MARK: - 订阅管理入口

/// 打开系统的订阅管理界面。
///
/// StoreKit 只在 iOS 提供 `showManageSubscriptions(in:)`；macOS 没有对应
/// API，只能打开 App Store 账户页的订阅区。两平台都交给系统处理，
/// 应用内不复制支付信息。
enum StoreSubscriptionManagement {
    static let appStoreSubscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")!

    /// 打开系统的订阅管理界面。
    ///
    /// - Parameter fallbackURL: App 提供的兜底地址；系统界面不可用时使用。
    @MainActor
    static func open(fallbackURL: URL? = nil) {
        let url = fallbackURL ?? appStoreSubscriptionsURL
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        #if os(iOS)
        if let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) {
            Task {
                try? await AppStore.showManageSubscriptions(in: scene)
            }
            return
        }
        #endif
        UIApplication.shared.open(url)
        #endif
    }
}
