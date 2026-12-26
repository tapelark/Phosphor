import PhosphorShared
import StoreKit
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

/// Settings: a tab on iPhone, a sheet on iPad. A standard grouped form, because people know
/// how one works. The shell provides the navigation stack.
struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    @State private var notice = PaywallCase.plans
    @State private var isRestoring = false
    @State private var isManagingPlan = false
    @State private var isShowingChoices = false

    var body: some View {
        Form {
            Section {} header: {
                SettingsTitle("Settings")
            }
            planSection
            ReminderSettings()
            helpSection
            aboutSection
        }
        .settingsForm()
        .navigationTitle("Settings")
        .toolbarTitleDisplayMode(.inline)
        .toolbarVisibility(model.isWide ? .automatic : .hidden, for: .navigationBar)
        .toolbar {
            if model.isWide {
                // The title scrolls with the form; this one is for VoiceOver.
                ToolbarItem(placement: .principal) { Color.clear.accessibilityHidden(true) }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark", role: .close) { model.sheet = nil }
                        .keyboardShortcut(.cancelAction)
                        .tint(.text)
                }
            }
        }
        .navigationDestination(isPresented: $isShowingChoices) { ChoicesScreen() }
        .manageSubscriptionsSheet(isPresented: $isManagingPlan)
        .onChange(of: isManagingPlan) { _, isOpen in
            // It may have been cancelled or changed there.
            if !isOpen { Task { await model.subscriptionChanged() } }
        }
        .purchaseAlerts($notice, restore: restore) {}
        .presentationSizing(SettingsSizing())
    }

    // MARK: - Your plan

    private var planSection: some View {
        Section {
            if model.hasPlan {
                ValueRow(title: model.plan?.period.rawValue ?? "Phosphor", value: model.plan?.detail(now: model.now) ?? "Active")
                    .settingsRow()
                Button { isManagingPlan = true } label: { OutsideRow(title: "Change or cancel") }
                    .settingsRow()
            } else {
                ValueRow(title: "No plan", value: model.lastPlanEnd.map { "Ended \($0.dayText(from: model.now))" } ?? "")
                    .settingsRow()
                Button { model.showPaywall() } label: {
                    Text("See plans").fontWeight(.semibold).foregroundStyle(.accent)
                }
                .settingsRow()
            }
            Button(action: restore) {
                HStack {
                    Text("Restore purchase")
                    Spacer()
                    if isRestoring { ProgressView().accessibilityLabel("One moment") }
                }
            }
            .settingsRow()
            .disabled(isRestoring)
        } header: {
            SettingsHeader("Your plan")
        }
    }

    private func restore() {
        guard !isRestoring else { return }
        isRestoring = true
        Task {
            notice = await model.restorePlan()
            isRestoring = false
        }
    }

    // MARK: - Help and about

    private var helpSection: some View {
        Section {
            NavigationLink("How Phosphor works", value: SettingsRoute.howItWorks)
                .settingsRow()
            Link(destination: WebPage.support) { OutsideRow(title: "Get help") }
                .settingsRow()
            // Not a route: the page is the same whether Settings is a tab or a sheet.
            Button { isShowingChoices = true } label: {
                NavigationLink("Your choices", destination: EmptyView())
            }
            .settingsRow()
            Button("Show setup again") { model.showWelcomeAgain() }
                .settingsRow()
        } header: {
            SettingsHeader("Help")
        }
    }

    private var aboutSection: some View {
        Section {
            Link(destination: WebPage.privacy) { OutsideRow(title: "Privacy Policy") }
                .settingsRow()
            Link(destination: WebPage.terms) { OutsideRow(title: "Terms of Use") }
                .settingsRow()
            Link(destination: WebPage.source) { OutsideRow(title: "Source code") }
                .settingsRow()
            NavigationLink("List and font credits", value: SettingsRoute.credits)
                .settingsRow()
            ValueRow(title: "Version", value: Self.version)
                .settingsRow()
        } header: {
            SettingsHeader("About")
        }
    }

    /// "1.0 (7)"
    private static let version: String = {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return "\(version) (\(build))"
    }()
}

/// The sheet on iPad, taller than a form's usual one so that less has to be scrolled.
private struct SettingsSizing: PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        ProposedViewSize(width: 560, height: 820)
    }
}

// MARK: - Reminders

private struct ReminderSettings: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var isPauseOn = false
    @State private var isFreeDaysOn = false
    /// iOS does not let Phosphor send anything.
    @State private var isBlocked = false

    var body: some View {
        Section {
            SwitchRow(title: "When a pause is over", isOn: isPauseOn, set: setPause)
                .settingsRow()
                .disabled(isBlocked)
            if model.plan?.isFree == true {
                SwitchRow(title: "Before the free days end", isOn: isFreeDaysOn, set: setFreeDays)
                    .settingsRow()
                    .disabled(isBlocked)
            }
            if isBlocked {
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                } label: {
                    OutsideRow(title: "Open Settings", isLink: true)
                }
                .settingsRow()
            }
        } header: {
            SettingsHeader("Reminders")
        } footer: {
            if isBlocked {
                Text("Notifications are off for Phosphor.")
                    .foregroundStyle(.text2)
            }
        }
        // Again when coming back from iOS Settings.
        .task(id: scenePhase == .active) { await read() }
    }

    private func read() async {
        if model.isDemo {
            isBlocked = ScreenshotMode.state == "notifications-off"
            (isPauseOn, isFreeDaysOn) = (!isBlocked, !isBlocked)
            return
        }
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        isBlocked = status == .denied
        isPauseOn = status == .authorized && PauseReminder.isEnabled
        isFreeDaysOn = status == .authorized && FreeDaysReminder.isWanted
    }

    private func setPause(_ isOn: Bool) {
        isPauseOn = isOn
        guard !model.isDemo else { return }
        Task {
            _ = await PauseReminder.setEnabled(isOn)
            await read()
        }
    }

    private func setFreeDays(_ isOn: Bool) {
        isFreeDaysOn = isOn
        guard !model.isDemo else { return }
        Task {
            await FreeDaysReminder.setWanted(isOn)
            await read()
        }
    }
}

// MARK: - Your choices

/// The switches and allowed sites, to a file and back.
private struct ChoicesScreen: View {
    @Environment(AppModel.self) private var model
    @State private var file: ChoicesDocument?
    @State private var isSaving = false
    @State private var isLoading = false
    @State private var result: String?

    var body: some View {
        Form {
            Section {
                Button("Save to a file") {
                    file = try? ChoicesDocument(data: Data(contentsOf: model.saveChoices()))
                    isSaving = file != nil
                }
                .settingsRow()
                // Each panel on its own row: with one on the form, the other never opens.
                .fileExporter(
                    isPresented: $isSaving, document: file, contentType: .json, defaultFilename: "Phosphor choices"
                ) { _ in }
                Button("Load from a file") { isLoading = true }
                    .settingsRow()
                    .fileImporter(isPresented: $isLoading, allowedContentTypes: [.json]) { picked in
                        guard case .success(let url) = picked else { return }
                        Task { await load(url) }
                    }
            } header: {
                SettingsTitle("Your choices")
                    .padding(.bottom, Space.l)
            } footer: {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Your switches and allowed sites.")
                        .foregroundStyle(.text2)
                    if let result {
                        Text(verbatim: result)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.text)
                            .transition(.opacity)
                    }
                }
                .padding(.top, Space.xxs)
            }
        }
        .settingsForm()
        .navigationTitle("Your choices")
        .toolbarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Color.clear.accessibilityHidden(true) } }
    }

    private func load(_ url: URL) async {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        let count = await model.loadChoices(from: url)
        let text = switch count {
        case nil: "This file isn\u{2019}t from Phosphor."
        case 0?: "Loaded. No sites allowed."
        case 1?: "Loaded. 1 site allowed."
        case let count?: "Loaded. \(count) sites allowed."
        }
        withAnimation { result = text }
        AccessibilityNotification.Announcement(text).post()
    }
}

private struct ChoicesDocument: FileDocument {
    static let readableContentTypes = [UTType.json]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

// MARK: - Parts

/// The screen's title, scrolling with the form.
private struct SettingsTitle: View {
    let text: LocalizedStringResource

    init(_ text: LocalizedStringResource) { self.text = text }

    var body: some View {
        BigText(text, .title)
            .foregroundStyle(.text)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowInsets(EdgeInsets(top: 0, leading: 3, bottom: 0, trailing: 3))
    }
}

private struct SettingsHeader: View {
    let text: LocalizedStringResource

    init(_ text: LocalizedStringResource) { self.text = text }

    var body: some View {
        Text(text)
            .font(.callout.weight(.semibold))
            .foregroundStyle(.text2)
            .textCase(nil)
    }
}

private struct SwitchRow: View {
    let title: LocalizedStringResource
    let isOn: Bool
    let set: @MainActor (Bool) -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: Space.s) {
            Text(title)
                .opacity(isEnabled ? 1 : 0.5)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            // The label apart from the switch, whose track gets a colour of its own.
            Toggle(isOn: Binding(get: { isOn }, set: { set($0) })) { Text(title) }
                .labelsHidden()
                .phosphorSwitch(isOn: isOn)
        }
    }
}

private struct ValueRow: View {
    let title: String
    let value: String

    var body: some View {
        LabeledContent {
            Text(verbatim: value).foregroundStyle(.text2)
        } label: {
            Text(verbatim: title)
        }
    }
}

/// A row that leaves the app, or opens something of the system's.
private struct OutsideRow: View {
    let title: LocalizedStringResource
    var isLink = false

    var body: some View {
        HStack {
            Text(title)
                .fontWeight(isLink ? .semibold : .regular)
                .foregroundStyle(isLink ? .accent : .text)
            Spacer()
            Image(systemName: "arrow.up.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.text2)
                .accessibilityHidden(true)
        }
        .contentShape(.rect)
    }
}

private extension View {
    func settingsRow() -> some View {
        foregroundStyle(.text, .text2)
            .listRowBackground(Color.surface)
            .listRowSeparatorTint(.line)
    }

    func settingsForm() -> some View { modifier(SettingsForm()) }
}

private struct SettingsForm: ViewModifier {
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    func body(content: Content) -> some View {
        content
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(.page)
            .contentMargins(.top, Space.xs, for: .scrollContent)
            // On its side a phone has margins of its own, for the camera.
            .contentMargins(.horizontal, verticalSizeClass == .compact ? nil : Space.buttonEdge, for: .scrollContent)
            .environment(\.defaultMinListRowHeight, 50)
    }
}
