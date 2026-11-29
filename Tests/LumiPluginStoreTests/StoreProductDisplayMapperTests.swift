import Foundation
import ProviderStore
import Testing
@testable import LumiPluginStore

/// 商品展示映射的测试：档位来自注入的商品表，占位商品被过滤。
@Suite("商品展示映射")
struct StoreProductDisplayMapperTests {

    private struct FakeProduct: StoreProductSource {
        let id: String
        var displayName: String { id }
        var displayPrice: String { "US$1.00" }
        var productDescription: String { "" }
        var isSubscriptionProduct: Bool { true }
        var subscriptionGroupName: String? { "Pro" }
        var subscriptionGroupID: String? { "pro" }
        var subscriptionPeriodDescription: String? { "1 month" }
        var hasTrialOffer: Bool { false }
    }

    private let catalog = StaticStoreProductCatalog([
        "com.example.pro.monthly": .pro,
        "com.example.pro.yearly": .pro,
    ])

    @Test("档位取自注入的商品表")
    func mapsTierFromCatalog() {
        let display = StoreProductDisplayMapper.display(
            for: FakeProduct(id: "com.example.pro.monthly"),
            catalog: catalog
        )

        #expect(display.tier == .pro)
    }

    @Test("未登记商品回落免费档")
    func unknownProductFallsBackToFree() {
        let display = StoreProductDisplayMapper.display(
            for: FakeProduct(id: "com.example.unknown"),
            catalog: catalog
        )

        #expect(display.tier == .none)
    }

    @Test("占位商品被过滤且组内按周期排序")
    func filtersPlaceholdersAndSortsByPeriod() {
        let yearly = FakeProduct(id: "com.example.pro.yearly")
        let monthly = FakeProduct(id: "com.example.pro.monthly")
        let placeholder = FakeProduct(id: "com.example.placeholder")

        let groups = StoreProductDisplayMapper.groups(
            for: [yearly, placeholder, monthly],
            catalog: catalog,
            placeholderProductIDs: [placeholder.id]
        )

        #expect(groups.count == 1)
        #expect(groups[0].id == "pro")
        #expect(groups[0].products.map(\.id) == [monthly.id, yearly.id])
    }

    @Test("无订阅组商品归入未知组")
    func groupsProductsWithoutGroup() {
        let groups = StoreProductDisplayMapper.groups(
            from: [
                StoreProductDisplay(
                    id: "com.example.lifetime",
                    displayName: "Lifetime",
                    displayPrice: "US$50.00",
                    isSubscription: false
                ),
            ],
            source: [
                StoreProductDisplayMapperTests.SourcelessProduct(),
            ]
        )

        #expect(groups.count == 1)
        #expect(groups[0].id == StoreProductDisplayMapper.unknownGroupID)
        #expect(groups[0].name == StoreProductDisplayMapper.unknownGroupName)
    }

    private struct SourcelessProduct: StoreProductSource {
        var id: String { "com.example.lifetime" }
        var displayName: String { "Lifetime" }
        var displayPrice: String { "US$50.00" }
        var productDescription: String { "" }
        var isSubscriptionProduct: Bool { false }
        var subscriptionGroupName: String? { nil }
        var subscriptionGroupID: String? { nil }
        var subscriptionPeriodDescription: String? { nil }
        var hasTrialOffer: Bool { false }
    }
}
