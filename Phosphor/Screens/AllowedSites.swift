import SwiftUI

/// "Always allowed", at the bottom of Blocking: the addresses the lists do not touch.
struct AllowedSites: View {
    /// A title as large as "What to block" above it.
    var isRoomy = false

    @Environment(AppModel.self) private var model
    private let motion = Motion()
    /// Where the row was that has just been removed. Its undo takes that place, so nothing
    /// moves under the finger.
    @State private var removedIndex = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if rows.isEmpty {
                Hairline()
                Text("Nothing here yet. If Phosphor blocks a site you need, allow it.")
                    .foregroundStyle(.text2)
                    .padding(.vertical, Space.m)
                    .transition(.opacity)
            }
            ForEach(rows) { row in
                VStack(spacing: 0) {
                    Hairline()
                    switch row {
                    case .allowed(let site): allowed(site)
                    case .removed(let site): removed(site)
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(motion.animation(.answer), value: rows)
    }

    // MARK: - Rows

    private enum Row: Identifiable, Hashable {
        case allowed(String), removed(String)
        var id: Self { self }
    }

    private var rows: [Row] {
        var rows = model.allowedSites.map(Row.allowed)
        if let removed = model.removedSite {
            rows.insert(.removed(removed.site), at: min(removedIndex, rows.count))
        }
        return rows
    }

    private var header: some View {
        // Beside the title, or below it when large text needs the width.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                title.lineLimit(1).fixedSize()
                Spacer(minLength: Space.m)
                allowButton.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                title
                allowButton
            }
        }
        .padding(.bottom, isRoomy ? Space.xs : 0)
    }

    private var title: some View {
        BigText("Always allowed", isRoomy ? .title : .name)
            .foregroundStyle(.text)
            .accessibilityAddTraits(.isHeader)
    }

    private var allowButton: some View {
        Button("Allow a site") { model.sheet = .allowSite }
            .buttonStyle(.phosphorLink)
    }

    private func allowed(_ site: String) -> some View {
        HStack(spacing: Space.xs) {
            Text(verbatim: site.breakingAtDots)
                .accessibilityLabel(Text(verbatim: site))
                .foregroundStyle(.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Remove \(site)", systemImage: "xmark") {
                removedIndex = model.allowedSites.firstIndex(of: site) ?? 0
                model.removeAllowed(site)
                AccessibilityNotification.Announcement("\(site) removed.").post()
            }
            .labelStyle(.iconOnly)
            .font(.callout.weight(.semibold))
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .foregroundStyle(.text2)
            .buttonStyle(.plain)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
            .hoverEffect(.highlight)
            // The mark lines up with the switches above; what can be tapped is wider.
            .padding(.trailing, -14)
        }
        .frame(minHeight: ControlHeight.row)
    }

    private func removed(_ site: String) -> some View {
        HStack(spacing: Space.xs) {
            Text("\(site.breakingAtDots) removed.")
                .accessibilityLabel("\(site) removed.")
                .foregroundStyle(.text2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Undo") { model.undoRemoval() }
                .buttonStyle(.phosphorLink)
        }
        .frame(minHeight: ControlHeight.row)
    }
}
