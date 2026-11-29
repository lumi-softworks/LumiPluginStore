import LumiUI
import SwiftUI

// MARK: - 法律链接

/// 商店底部的法律链接：隐私政策与许可协议。
///
/// App Store 审核要求订阅类商品在**购买前**可读到这两份文档，因此链接
/// 必须出现在商品列表所在的同一页。
struct StoreLegalLinksView: View {
    @LumiTheme private var theme

    var links: LumiStoreLegalLinks = .coffic

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: AppUI.Spacing.md) {
                linkItems
            }

            // 窄屏（iPhone）放不下时改为竖排，避免链接被截断。
            VStack(spacing: AppUI.Spacing.xs) {
                linkItems
            }
        }
        .foregroundStyle(theme.primary)
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    @ViewBuilder
    private var linkItems: some View {
        if let privacyPolicyURL = links.privacyPolicyURL {
            link(privacyPolicyURL, title: storeLocalization.string("Privacy Policy"), icon: "hand.raised.fill")
        }
        if let licenseAgreementURL = links.licenseAgreementURL {
            link(licenseAgreementURL, title: storeLocalization.string("License Agreement"), icon: "doc.text.fill")
        }
    }

    private func link(_ url: URL, title: String, icon: String) -> some View {
        Link(destination: url) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: icon)
            }
            .font(AppUI.Typography.footnote)
        }
    }
}
