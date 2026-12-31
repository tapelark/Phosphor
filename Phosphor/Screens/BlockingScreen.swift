import PhosphorShared
import SwiftUI

/// What to block and what to let through: the Blocking tab on iPhone. The shell provides
/// the navigation stack; `model.showBlocking(kind)` or a `NavigationLink(value: kind)`
/// opens a detail.
struct BlockingScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    BigText("What to block", .title)
                        .foregroundStyle(.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(model.switchesLine)
                        .foregroundStyle(.text2)
                }
                .padding(.horizontal, Space.textEdge)
                KindList(trailingEdge: Space.buttonEdge)
                    .padding(.top, Space.m)
                    .padding(.leading, Space.buttonEdge)
                AllowedSites()
                    .padding(.horizontal, Space.textEdge)
                    .padding(.top, Space.xl)
                ChangesNote()
                    .padding(.horizontal, Space.textEdge)
                    .padding(.top, Space.l)
            }
            .padding(.top, Space.xs)
            .padding(.bottom, Space.l)
        }
        .background(.page)
        .toolbarVisibility(.hidden, for: .navigationBar)
    }
}

/// The same on iPad, below the check field. The shell provides the scroll view and the
/// margins.
struct BlockingPanel: View {
    @Environment(AppModel.self) private var model
    @State private var width: CGFloat = 770

    private var isRoomy: Bool { width >= 560 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Hairline()
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    title
                    Spacer(minLength: Space.l)
                    Text(model.switchesLine).foregroundStyle(.text2)
                }
                VStack(alignment: .leading, spacing: Space.xxs) {
                    title
                    Text(model.switchesLine).foregroundStyle(.text2)
                }
            }
            .padding(.top, Space.l)
            KindList(isRoomy: isRoomy)
                .padding(.top, Space.m)
                .padding(.leading, -2)
            Hairline()
                .padding(.top, Space.l)
            AllowedSites(isRoomy: isRoomy)
                .padding(.top, Space.l)
            ChangesNote()
                .padding(.top, Space.m)
            // On iPhone this stands under the answer. Here the answer is a single line.
            Text(SiteAnswer.privacyLine)
                .font(.subheadline)
                .foregroundStyle(.text2)
                .padding(.top, Space.xs)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }

    private var title: some View {
        BigText("What to block", .title)
            .foregroundStyle(.text)
            .accessibilityAddTraits(.isHeader)
    }
}

private extension AppModel {
    /// The switches say what is blocked while protection is on, and nothing about now.
    var switchesLine: LocalizedStringKey {
        state.isOn || state.kind == .pausing
            ? "Switched on means blocked."
            : "Switched on means blocked, once protection is on."
    }
}

/// The four switches, each with its lamp on the stem.
private struct KindList: View {
    var isRoomy = false
    /// How far the switches stay away from the trailing edge. The lines between the rows
    /// run on to it.
    var trailingEdge: CGFloat = 0

    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(FilterCategory.allCases) { kind in
                    row(kind)
                }
            }
        } else {
            PerchList(width: isRoomy ? 48 : 46) {
                ForEach(FilterCategory.allCases) { kind in
                    PerchRow(
                        model.isBlocking(kind) ? .lit : .unlit,
                        radius: isRoomy ? 15 : 14,
                        spacing: isRoomy ? 24 : 17
                    ) {
                        row(kind)
                    }
                }
            }
        }
    }

    private func row(_ kind: FilterCategory) -> some View {
        KindRow(kind: kind, isRoomy: isRoomy, trailingEdge: trailingEdge)
            .overlay(alignment: .bottom) {
                if kind != FilterCategory.allCases.last { Hairline() }
            }
    }
}

/// The name opens the detail; the switch only switches.
private struct KindRow: View {
    let kind: FilterCategory
    let isRoomy: Bool
    let trailingEdge: CGFloat

    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xs))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            NavigationLink(value: kind) {
                VStack(alignment: .leading, spacing: isRoomy ? 5 : 3) {
                    name
                    Text(model.isBlocking(kind) ? kind.blockedLine : FilterCategory.openLine)
                        .font(isRoomy ? .callout : .subheadline)
                        .foregroundStyle(.text2)
                        .multilineTextAlignment(.leading)
                }
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(RowButtonStyle())
            .padding(.trailing, isLarge ? trailingEdge : 0)
            KindSwitch(kind: kind, showsLabel: isLarge)
                .padding(.bottom, isLarge ? Space.m : 0)
                .padding(.trailing, trailingEdge)
        }
    }

    private var name: some View {
        HStack(spacing: 7) {
            BigText(verbatim: kind.name, isRoomy ? .lead : .name)
                .foregroundStyle(.text)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.text2)
                // Level with the small letters, not with the capital.
                .padding(.top, 3)
                .accessibilityHidden(true)
        }
    }
}

/// A row that opens something: it dims while pressed and shows the pointer.
private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .hoverEffect(.highlight)
    }
}

private struct ChangesNote: View {
    var body: some View {
        // On a Mac, closing the window leaves Safari running.
        Text(Device.current == .mac
            ? "Changes reach an app the next time you open it. Using Safari? Quit it and open it again."
            : "Changes reach an app the next time you open it. Using Safari? Close it and open it again.")
            .font(.subheadline)
            .foregroundStyle(.text2)
            .fixedSize(horizontal: false, vertical: true)
    }
}
