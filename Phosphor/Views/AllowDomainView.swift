import PhosphorShared
import SwiftUI

/// Adds a domain that the lists should not block.
struct AllowDomainView: View {
    let viewModel: FilterListViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var input = ""

    private var domain: String? { DomainName.parse(input) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("example.com", text: $input)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityLabel("Domain to allow")
                } header: {
                    Text("Domain")
                } footer: {
                    Text("Allows this domain, with or without www in front. Subdomains that a list names separately stay blocked. If a list blocks the parent domain, allow the parent instead.")
                        .foregroundStyle(PhosphorTheme.ink400)
                }
                .listRowBackground(PhosphorTheme.ink900)
            }
            .scrollContentBackground(.hidden)
            .background(PhosphorTheme.ink950.ignoresSafeArea())
            .navigationTitle("Allow a domain")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(PhosphorTheme.ink950, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Allow") {
                        guard let domain else { return }
                        viewModel.allowDomain(domain)
                        dismiss()
                    }
                    .disabled(domain == nil)
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(PhosphorTheme.ink950)
        .tint(PhosphorTheme.phosphor)
    }
}

#Preview {
    AllowDomainView(viewModel: FilterListViewModel())
}
