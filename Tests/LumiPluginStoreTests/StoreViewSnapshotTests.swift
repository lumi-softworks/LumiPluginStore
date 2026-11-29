#if os(macOS)
import AppKit
import Foundation
import LumiUI
import SwiftUI
import Testing
@testable import LumiPluginStore

/// 商店视图离屏渲染快照：把改版后的关键组件渲染成 PNG，便于人工核对布局。
///
/// 只在设置了 `STORE_SNAPSHOT_DIR` 环境变量时执行——默认不落盘，
/// 避免测试运行器产生无意义文件。
@Suite("商店视图快照", .enabled(if: ProcessInfo.processInfo.environment["STORE_SNAPSHOT_DIR"] != nil))
@MainActor
struct StoreViewSnapshotTests {

    @Test("渲染权益矩阵与方案卡片（浅色/深色）")
    func renderStoreSurfaces() throws {
        let dir = ProcessInfo.processInfo.environment["STORE_SNAPSHOT_DIR"]!
        try FileManager.default.createDirectory(
            atPath: dir, withIntermediateDirectories: true
        )

        for scheme in [ColorScheme.light, .dark] {
            let name = scheme == .light ? "light" : "dark"
            let background: Color = scheme == .light ? .white : Color(white: 0.12)

            try render(
                comparison(isPro: false, background: background),
                size: CGSize(width: 420, height: 230),
                scheme: scheme,
                to: "\(dir)/matrix-free-\(name).png"
            )

            try render(
                comparison(isPro: true, background: background),
                size: CGSize(width: 420, height: 230),
                scheme: scheme,
                to: "\(dir)/matrix-pro-\(name).png"
            )

            try render(
                plans(background: background),
                size: CGSize(width: 420, height: 460),
                scheme: scheme,
                to: "\(dir)/plans-\(name).png"
            )

            // iPhone SE 级别的窄屏：验证矩阵与卡片不会挤压截断。
            try render(
                comparison(isPro: false, background: background),
                size: CGSize(width: 320, height: 320),
                scheme: scheme,
                to: "\(dir)/matrix-narrow-\(name).png"
            )

            try render(
                plans(background: background),
                size: CGSize(width: 320, height: 560),
                scheme: scheme,
                to: "\(dir)/plans-narrow-\(name).png"
            )
        }
    }

    private var sampleRows: [LumiStoreFeatureRow] {
        [
            LumiStoreFeatureRow(
                id: "documents",
                title: storeLocalization.string("Sub-documents"),
                free: .text(String(format: storeLocalization.string("Up to %d"), 10)),
                pro: .text(storeLocalization.string("Unlimited"))
            ),
            LumiStoreFeatureRow(
                id: "sync",
                title: storeLocalization.string("Multi-device sync"),
                free: .none,
                pro: .check
            ),
            LumiStoreFeatureRow(
                id: "early-access",
                title: storeLocalization.string("Early access to new features"),
                free: .none,
                pro: .check
            ),
        ]
    }

    private func comparison(isPro: Bool, background: Color) -> some View {
        StoreVersionComparisonView(isPro: isPro, rows: sampleRows)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background)
    }

    private func plans(background: Color) -> some View {
        let annual = StoreProductDisplay(
            id: "com.example.pro.annual",
            displayName: "Pro Annual",
            displayPrice: "US$28.00",
            tier: .pro,
            isSubscription: true,
            subscriptionPeriodValue: 1,
            subscriptionPeriodUnit: .year
        )
        let monthly = StoreProductDisplay(
            id: "com.example.pro.monthly",
            displayName: "Pro Monthly",
            displayPrice: "US$3.00",
            tier: .pro,
            isSubscription: true,
            subscriptionPeriodValue: 1,
            subscriptionPeriodUnit: .month
        )
        let recommendation = StorePlanPricing.recommendation(
            for: [annual, monthly],
            locale: Locale(identifier: "en_US")
        )

        return VStack(spacing: 12) {
            StoreProductCard(
                product: annual,
                isPurchased: false,
                isPurchasing: false,
                isRecommended: recommendation.recommendedProductID == annual.id,
                savingsPercent: recommendation.savingsPercent,
                onPurchase: {}
            )
            StoreProductCard(
                product: monthly,
                isPurchased: false,
                isPurchasing: false,
                isRecommended: recommendation.recommendedProductID == monthly.id,
                savingsPercent: nil,
                onPurchase: {}
            )
            StoreProductCard(
                product: monthly,
                isPurchased: true,
                isPurchasing: false,
                isRecommended: false,
                savingsPercent: nil,
                onPurchase: {}
            )
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background)
    }

    private func render(_ view: some View, size: CGSize, scheme: ColorScheme, to path: String) throws {
        let renderer = ImageRenderer(
            content: view
                .environment(\.colorScheme, scheme)
                .frame(width: size.width, height: size.height)
        )
        renderer.scale = 2
        #if os(macOS)
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let data = rep.representation(using: .png, properties: [:]) else {
            Issue.record("渲染失败：\(path)")
            return
        }
        try data.write(to: URL(fileURLWithPath: path))
        #endif
    }
}

#endif
