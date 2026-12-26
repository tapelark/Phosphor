import SwiftUI
import UniformTypeIdentifiers

/// Where an address is typed or pasted: on Check a site, in the panel on iPad and on
/// Allow a site.
///
/// Empty, it offers the system's paste button. With text in it, it shows what `trailing`
/// holds: a button to clear it, to check it, or both.
struct AddressField<Trailing: View>: View {
    @Binding private var address: String
    private let isFocused: FocusState<Bool>.Binding
    private let symbol: String?
    private let submitLabel: SubmitLabel
    private let minHeight: CGFloat
    private let submitsPaste: Bool
    private let submit: () -> Void
    private let trailing: Trailing

    @Environment(\.colorSchemeContrast) private var contrast

    /// `submit` is called for the keyboard's return key and, with `submitsPaste`, as soon
    /// as an address is pasted.
    init(
        _ address: Binding<String>,
        isFocused: FocusState<Bool>.Binding,
        symbol: String? = "magnifyingglass",
        submitLabel: SubmitLabel = .go,
        minHeight: CGFloat = ControlHeight.field,
        submitsPaste: Bool = true,
        submit: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        _address = address
        self.isFocused = isFocused
        self.symbol = symbol
        self.submitLabel = submitLabel
        self.minHeight = minHeight
        self.submitsPaste = submitsPaste
        self.submit = submit
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: Space.xxs) {
            if let symbol {
                Image(systemName: symbol)
                    .fontWeight(.medium)
                    .foregroundStyle(.text)
                    .padding(.trailing, 6)
                    .accessibilityHidden(true)
            }
            TextField(
                "Type an address", text: $address,
                prompt: Text("Type an address").foregroundStyle(.text2)
            )
            .focused(isFocused)
            .foregroundStyle(.text)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(submitLabel)
            .onSubmit(submit)
            .frame(maxWidth: .infinity)
            if address.isEmpty {
                PasteAddressButton { pasted in
                    address = pasted
                    if submitsPaste { submit() }
                }
            } else {
                trailing
            }
        }
        // It holds one line, and what is typed has to fit in it.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.leading, 18)
        .padding(.trailing, 5)
        .frame(minHeight: minHeight)
        .background {
            // The whole field takes the tap, not only its line of text. Behind the content,
            // because a gesture around it would take the touch from the paste button.
            shape.fill(.surface)
                .contentShape(shape)
                .onTapGesture { isFocused.wrappedValue = true }
        }
        .overlay {
            shape.strokeBorder(.controlLine, lineWidth: contrast == .increased ? 2 : 1.5)
                .allowsHitTesting(false)
        }
    }

    /// Fully round on one line, and no rounder than that when large text makes it taller.
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: minHeight / 2) }
}

/// Empties the field.
struct ClearAddressButton: View {
    let action: () -> Void

    var body: some View {
        Button("Clear", systemImage: "xmark", action: action)
            .labelStyle(.iconOnly)
            .font(.callout.weight(.semibold))
            .foregroundStyle(.text2)
            .buttonStyle(.plain)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
            .hoverEffect(.highlight)
    }
}

/// "Check", inside the field.
struct CheckAddressButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Check")
                .font(.headline)
                .fixedSize()
                .foregroundStyle(.buttonText)
                .padding(.horizontal, Space.m)
                .frame(minHeight: 44)
                .background(.button, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .hoverEffect(.lift)
    }
}

/// The system's own paste button: with it, iOS does not ask whether Phosphor may paste.
private struct PasteAddressButton: View {
    let action: (String) -> Void

    var body: some View {
        // A copied link can be an address, a text or both.
        PasteButton(supportedContentTypes: [.url, .plainText]) { items in
            guard let item = items.first else { return }
            Task {
                guard let text = await Self.text(in: item) else { return }
                action(text)
            }
        }
        .labelStyle(.titleOnly)
        .buttonBorderShape(.capsule)
        .tint(.button)
    }

    private static func text(in item: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            if item.canLoadObject(ofClass: URL.self) {
                _ = item.loadObject(ofClass: URL.self) { url, _ in continuation.resume(returning: url?.absoluteString) }
            } else {
                _ = item.loadObject(ofClass: String.self) { text, _ in continuation.resume(returning: text) }
            }
        }
    }
}
