import SwiftUI

/// Who made the lists and the fonts, pushed from Settings.
struct CreditsScreen: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: Space.m) {
                    BigText("List and font credits", .title)
                        .accessibilityAddTraits(.isHeader)
                    Text("Phosphor is built on the work of other people. Thank you.")
                }
                Hairline()
                credit(
                    "Peter Lowe\u{2019}s list",
                    "Ad servers, collected and checked by Peter Lowe.",
                    page: WebPage.peterLowe
                )
                credit(
                    "Unified Hosts and the adult list",
                    "Two lists that Steven Black puts together from many others. MIT licence.",
                    page: WebPage.stevenBlack, licence: .stevenBlack
                )
                credit(
                    "EasyPrivacy",
                    "By the EasyList authors. Phosphor uses the addresses that Firebog takes out of it. Creative Commons Attribution-ShareAlike 3.0.",
                    page: WebPage.easyPrivacy
                )
                credit(
                    "URLhaus",
                    "Addresses that spread harmful software, a project of abuse.ch.",
                    page: WebPage.urlhaus
                )
                Hairline()
                credit(
                    "Bagel Fat One",
                    "The big letters in the app. By the Bagel Fat Project Authors. SIL Open Font License 1.1.",
                    page: URL(string: "https://github.com/JAMO-TYPEFACE/BagelFat")!, licence: .bagelFatOne
                )
                credit(
                    "Figtree",
                    "The small letters on phosphor.online. By the Figtree Project Authors. SIL Open Font License 1.1.",
                    page: URL(string: "https://github.com/erikdkennedy/figtree")!
                )
            }
            .foregroundStyle(.text)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.textEdge)
            .padding(.bottom, Space.xl)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(.page)
        .navigationTitle("List and font credits")
        .toolbarTitleDisplayMode(.inline)
        // The title above scrolls; the bar's is for VoiceOver and the back button.
        .toolbar { ToolbarItem(placement: .principal) { Color.clear.accessibilityHidden(true) } }
    }

    private func credit(
        _ name: LocalizedStringResource, _ text: LocalizedStringResource, page: URL, licence: Licence? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            BigText(name, .name)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 7)
            Text(text)
            // Side by side, or stacked when large text needs the width.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.l) { links(page: page, licence: licence) }
                VStack(alignment: .leading, spacing: 0) { links(page: page, licence: licence) }
            }
        }
    }

    @ViewBuilder
    private func links(page: URL, licence: Licence?) -> some View {
        Link(destination: page) { UnderlinedLabel("Open its page") }
        if let licence {
            NavigationLink(value: SettingsRoute.licence(licence)) { UnderlinedLabel("Read the licence") }
                .buttonStyle(.plain)
        }
    }
}

/// Licences that have to travel with what they cover.
enum Licence: String {
    case stevenBlack = "LICENSE-StevenBlack"
    case bagelFatOne = "OFL-BagelFatOne"

    var text: String {
        // In the folder it has in the project, or flat, as `BundledListLoader` looks for the lists.
        let url = Bundle.main.url(forResource: rawValue, withExtension: "txt")
            ?? Bundle.main.url(forResource: rawValue, withExtension: "txt", subdirectory: "BundledLists")
        let file = url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        // Both are broken into lines of 80 letters, which are wider than an iPhone. A short
        // line is a heading or the end of a paragraph and stays one.
        let lines = file.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).filter { !$0.hasPrefix("---") }
        return zip(lines, lines.dropFirst() + [""]).reduce(into: "") { text, line in
            text += line.0 + (line.0.count > 55 && !line.1.isEmpty ? " " : "\n")
        }
    }
}

struct LicenceScreen: View {
    let licence: Licence

    var body: some View {
        ScrollView {
            Text(verbatim: licence.text)
                .font(.footnote)
                .foregroundStyle(.text)
                .textSelection(.enabled)
                .frame(maxWidth: 680, alignment: .leading)
                .padding(.horizontal, Space.textEdge)
                .padding(.bottom, Space.xl)
                .frame(maxWidth: .infinity)
        }
        .background(.page)
        .navigationTitle("Licence")
        .toolbarTitleDisplayMode(.inline)
    }
}
