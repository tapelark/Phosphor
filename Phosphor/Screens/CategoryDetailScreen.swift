import PhosphorShared
import SwiftUI

/// One kind of thing: what its lists hold and where they come from. Pushed in the Blocking
/// tab on iPhone and inside the panel on iPad.
struct CategoryDetailScreen: View {
    let kind: FilterCategory
    @Environment(AppModel.self) private var model
    @State private var width: CGFloat = 402

    /// Text starts where it does in the panel behind this one.
    private var edge: CGFloat {
        guard model.isWide else { return Space.buttonEdge }
        // The panel is this wide in a window of 1100, where its margin changes.
        return (width < 655 ? Space.buttonEdge : 33) - PanelInset.width
    }

    var body: some View {
        let detail = KindDetail(kind)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BigText(verbatim: kind.name, .title)
                    .foregroundStyle(.text)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 3)
                Text(detail.sentence)
                    .foregroundStyle(.text)
                    .padding(.top, Space.m)
                    .padding(.horizontal, 3)
                KindSwitch(kind: kind, showsLabel: true)
                    // Beside the switch there is no room for a larger "dangerous".
                    .dynamicTypeSize(...DynamicTypeSize.accessibility4)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 62)
                    .background(.surface, in: .rect(cornerRadius: Corner.group))
                    .padding(.top, 42)
                VStack(alignment: .leading, spacing: 30) {
                    section("What you may notice", detail.notice)
                    sources(detail)
                    Text(detail.sources.count > 1
                        ? "The lists come with the app and change when the app is updated."
                        : "The list comes with the app and changes when the app is updated.")
                        .font(.subheadline)
                        .foregroundStyle(.text2)
                }
                .padding(.top, 30)
                .padding(.horizontal, 3)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 640, alignment: .leading)
            .padding(.horizontal, edge)
            .padding(.bottom, Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .background(model.isWide ? Color.panel : .page)
        .navigationTitle(kind.name)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            // The large name below is the title; the system reads the other one.
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        }
        .environment(\.openURL, OpenURLAction { url in
            guard url == KindDetail.checkLink else { return .systemAction }
            model.openCheck()
            return .handled
        })
    }

    private func section(_ title: LocalizedStringResource, _ text: AttributedString) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            BigText(title, .name)
                .foregroundStyle(.text)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .foregroundStyle(.text)
        }
    }

    // MARK: - Sources

    private func sources(_ detail: KindDetail) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if let source = detail.sources.first, detail.sources.count == 1 {
                section(
                    "Where the list comes from",
                    AttributedString(detail.origin) + addresses(model.addressCount(of: kind)) + source.link
                )
            } else {
                section("Where the lists come from", AttributedString(detail.origin))
                ForEach(detail.sources, id: \.listName) { source in
                    Text(AttributedString("\(source.title).") + addresses(count(of: source)) + source.link)
                        .foregroundStyle(.text)
                }
            }
        }
    }

    private func count(of source: KindDetail.Source) -> Int {
        model.blockingLists(of: kind).first { $0.name == source.listName }?.ruleCount ?? 0
    }

    /// " 42,556 addresses. " Nothing before the first import has counted them.
    private func addresses(_ count: Int) -> AttributedString {
        AttributedString(count > 0 ? " \(count.formatted()) addresses. " : " ")
    }
}

/// The words of a detail page.
private struct KindDetail {
    struct Source {
        /// As in `bundled-lists.json`, which is what the store calls it too.
        let listName: String
        let title: String
        let page: URL

        var link: AttributedString { .link("Open\u{A0}its\u{A0}page", to: page) }
    }

    /// Opens Check a site instead of a web page.
    static let checkLink = URL(string: "phosphor:check")!

    let sentence: String
    let notice: AttributedString
    let origin: String
    let sources: [Source]

    init(_ kind: FilterCategory) {
        switch kind {
        case .ads:
            sentence = "Banners, pop-ups and the companies that serve them."
            notice = "Empty spaces where ads were. Ads that come from the same address as the page, and most ads inside videos, can still show."
            origin = "Peter Lowe\u{2019}s list and StevenBlack\u{2019}s Unified Hosts, two public lists."
            sources = [
                Source(listName: "Peter Lowe's Ad Servers", title: "Peter Lowe\u{2019}s list", page: WebPage.peterLowe),
                Source(listName: "StevenBlack Unified Hosts", title: "Unified Hosts", page: WebPage.stevenBlack),
            ]
        case .trackers:
            sentence = "Companies that follow you from site to site to learn what you read, buy and look for."
            notice = "Most sites work as before. If one doesn\u{2019}t, " + .link("check it", to: Self.checkLink) + " and allow it."
            origin = "EasyPrivacy, a public list kept by volunteers."
            sources = [Source(listName: "EasyPrivacy Domains", title: "EasyPrivacy", page: WebPage.easyPrivacy)]
        case .malware:
            sentence = "Sites known for spreading harmful software."
            notice = "A page that won\u{2019}t open. That\u{2019}s the point. No list knows every bad site, so stay careful."
            origin = "URLhaus, a public list of addresses that spread harmful software."
            sources = [Source(listName: "URLhaus Malware", title: "URLhaus", page: WebPage.urlhaus)]
        case .adultContent:
            sentence = "Known pornography sites."
            notice = "Pages that won\u{2019}t open. New or little-known sites can still get through. To set limits a child can\u{2019}t undo, use Screen Time as well."
            origin = "StevenBlack\u{2019}s adult list, a public list."
            sources = [Source(listName: "StevenBlack Adult", title: "StevenBlack\u{2019}s adult list", page: WebPage.stevenBlack)]
        }
    }
}

private extension AttributedString {
    /// Underlined, so that it does not depend on its colour.
    static func link(_ text: String, to url: URL) -> AttributedString {
        var link = AttributedString(text)
        link.link = url
        link.underlineStyle = .single
        link.inlinePresentationIntent = .stronglyEmphasized
        return link
    }
}
