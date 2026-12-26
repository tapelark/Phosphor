import PhosphorShared
import SwiftUI

/// The sheet behind "Allow a site".
struct AllowSiteScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var isFieldFocused: Bool
    @State private var address = ""
    @State private var problem: Problem?
    @State private var isSaving = false
    @State private var height: CGFloat = 380

    private enum Problem: String {
        case notAnAddress = "That doesn\u{2019}t look like an address. Try something like example.com."
        case alreadyAllowed = "You already allow this one."
        case notSaved = "That didn\u{2019}t work. Try again."
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    BigText("Allow a site", .title)
                        .foregroundStyle(.text)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, 3)
                    // Allowing weakens protection, so what was pasted is there to read first.
                    AddressField(
                        $address, isFocused: $isFieldFocused,
                        symbol: nil, submitLabel: .done, submitsPaste: false, submit: allow
                    ) {
                        ClearAddressButton { address = "" }
                    }
                    .padding(.top, Space.m)
                    Text(problem?.rawValue ?? "Allows this address, with or without www. If a list names the whole site, that is allowed too. Other addresses on a list stay blocked.")
                        .font(.subheadline)
                        .fontWeight(problem == nil ? .regular : .semibold)
                        .foregroundStyle(problem == nil ? .text2 : .accent)
                        .padding(.top, Space.s)
                        .padding(.horizontal, 3)
                    Button("Allow", action: allow)
                        .buttonStyle(.phosphorMain)
                        .disabled(address.isEmpty || isSaving)
                        .padding(.top, Space.l)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.buttonEdge)
                .padding(.bottom, Space.m)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            // Large text scrolls, and must not run into the close button.
            .scrollEdgeEffectStyle(dynamicTypeSize.isAccessibilitySize ? .hard : .automatic, for: .top)
            .background(.page)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .close) { model.sheet = nil }
                        .tint(.text)
                }
            }
        }
        .presentationDetents([.height(height + 72)])
        .presentationBackground(.page)
        .onChange(of: address) { problem = nil }
        .onAppear { isFieldFocused = true }
    }

    private func allow() {
        guard !isSaving else { return }
        guard let site = DomainName.parse(address) else { return show(.notAnAddress) }
        guard !model.allowedSites.contains(site) else { return show(.alreadyAllowed) }
        isSaving = true
        Task {
            await model.allow(site)
            isSaving = false
            if model.allowedSites.contains(site) {
                model.sheet = nil
            } else {
                show(.notSaved)
            }
        }
    }

    private func show(_ problem: Problem) {
        self.problem = problem
        isFieldFocused = true
        AccessibilityNotification.Announcement(problem.rawValue).post()
    }
}
