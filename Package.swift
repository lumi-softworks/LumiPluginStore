// swift-tools-version: 6.0
// LumiPluginStore：Lumi 体系共享的商店插件（设置页、购买面板、权益能力）。
//
// 分层：
// - ProviderStore（LumiProviders）：商店**契约**（档位、权益快照、能力协议）。
// - KitStoreKit（LumiStoreKit）：商店**机制**（交易监听、校准、拉取、购买、恢复）。
// - LumiPluginStore（本包）：商店**功能与 UI**；App 通过 `LumiStoreConfiguration`
//   注入商品表、权益文案与品牌参数。
import PackageDescription

let package = Package(
    name: "LumiPluginStore",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
        .visionOS(.v1)
    ],
    products: [
        .library(name: "LumiPluginStore", targets: ["LumiPluginStore"])
    ],
    dependencies: [
        .package(url: "https://github.com/lumi-softworks/LumiKernel.git", from: "1.1.0"),
        .package(url: "https://github.com/lumi-softworks/LumiProviders.git", from: "1.21.0"),
        .package(url: "https://github.com/lumi-softworks/LumiStoreKit.git", from: "1.0.4"),
        .package(url: "https://github.com/lumi-softworks/LumiSettings.git", from: "1.1.0"),
        .package(url: "https://github.com/lumi-softworks/LumiUI.git", from: "1.12.0"),
        .package(url: "https://github.com/lumi-softworks/LumiLogging.git", from: "1.0.1"),
        .package(url: "https://github.com/lumi-softworks/LumiLocalization.git", from: "1.0.1"),
    ],
    targets: [
        .target(
            name: "LumiPluginStore",
            dependencies: [
                .product(name: "KernelCore", package: "LumiKernel"),
                .product(name: "ProviderStore", package: "LumiProviders"),
                .product(name: "ProviderRootView", package: "LumiProviders"),
                .product(name: "KitStoreKit", package: "LumiStoreKit"),
                .product(name: "ProviderSettingView", package: "LumiSettings"),
                .product(name: "LumiUI", package: "LumiUI"),
                .product(name: "LumiLoggingKit", package: "LumiLogging"),
                .product(name: "LumiLocalizationKit", package: "LumiLocalization"),
            ],
            path: "Sources/LumiPluginStore",
            resources: [.process("Resources/Localizable.xcstrings")]
        ),
        .testTarget(
            name: "LumiPluginStoreTests",
            dependencies: [
                "LumiPluginStore",
                .product(name: "ProviderStore", package: "LumiProviders"),
                .product(name: "KitStoreKit", package: "LumiStoreKit"),
            ],
            path: "Tests/LumiPluginStoreTests"
        )
    ]
)
