import Foundation
import LumiLocalizationKit

/// 商店插件的本地化服务（绑定本模块资源 bundle）。
///
/// `Bundle.module` 在本文件中书写，词法解析为本模块的资源 bundle，
/// 因此调用点只需 `storeLocalization.string("...")`。
public let storeLocalization = PluginLocalization(bundle: .module)
