import SwiftUI

/// The line between open rows. Decoration only.
struct Hairline: View {
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Rectangle()
            .fill(.line)
            .frame(height: max(1, 1 / displayScale))
            .accessibilityHidden(true)
    }
}

extension View {
    /// The colours of a system switch. The track behind it keeps the "off" position
    /// visible on our grounds, where the system's own grey nearly disappears.
    func phosphorSwitch(isOn: Bool) -> some View {
        tint(.switchOn)
            .background {
                if !isOn { Capsule().fill(.switchOff) }
            }
    }
}

/// The label of a link among text. Underlined, so that it does not depend on its colour.
struct UnderlinedLabel: View {
    private let text: LocalizedStringResource

    init(_ text: LocalizedStringResource) { self.text = text }

    var body: some View {
        Text(text)
            .fontWeight(.semibold)
            .underline()
            .foregroundStyle(.accent)
            .frame(minHeight: 44)
            .contentShape(.rect)
    }
}
