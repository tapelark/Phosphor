import PhosphorShared
import SwiftUI

/// Setup, one page for each `SetupStep`. The stem holds the steps and the firefly sits on
/// the current one.
struct SetupScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let motion = Motion()
    /// Waiting for the answer to iOS's question.
    @State private var isAsking = false
    @State private var hasFailed = false

    var body: some View {
        StepsPage { size in
            BigText(title, size.isLarge ? .answer : .title)
                .foregroundStyle(.text)
                .fixedSize(horizontal: false, vertical: true)
                // Any larger and a long word would break.
                .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                .padding(.bottom, dynamicTypeSize.isAccessibilitySize ? Space.m : 0)
                .accessibilityAddTraits(.isHeader)
            if let sentence {
                Text(sentence)
                    .font(size.isLarge ? .title3.weight(.medium) : .body.weight(.medium))
                    .foregroundStyle(.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } steps: { size in
            PerchSteps(
                steps: steps,
                current: current,
                // These are dates, and the firefly sits on one that is still to come.
                saysNow: model.setupStep != .reminder,
                pose: model.setupStep == .refused ? .off : .on,
                light: model.setupStep == .refused ? .haloOff : .ring1,
                size: size
            )
        } actions: {
            actions
        }
        .animation(motion.animation(.comesOn), value: model.setupStep)
        .task { if model.offers.isEmpty { await model.loadOffers() } }
        .task(id: PlanKey(hasPlan: model.hasPlan, isPaywallOpen: model.isPaywallPresented)) { await followPlan() }
        .alert("That didn\u{2019}t work.", isPresented: $hasFailed) {
            Button("Try again", action: ask)
            Button("Close", role: .cancel) {}
        } message: {
            Text("\(model.device.system) didn\u{2019}t finish setting up. Try again in a moment. If that doesn\u{2019}t help, restart your \(model.device.name).")
        }
    }

    // MARK: - Words

    private var title: LocalizedStringResource {
        switch model.setupStep {
        case .choosePlan: "Three small steps."
        case .sayYes: "Now say yes once."
        case .refused: "\(model.device.system) needs a yes."
        case .reminder: "Want a reminder?"
        }
    }

    private var sentence: LocalizedStringResource? {
        switch model.setupStep {
        case .choosePlan, .sayYes: nil
        case .refused: "Without it, Phosphor can\u{2019}t block anything. You can answer again now, or later in \(model.device.settings)."
        case .reminder: "We can tell you 2 days before your free days end, and if your plan stops. Nothing else, unless you ask for\u{00A0}it."
        }
    }

    private var current: Int { model.setupStep == .choosePlan ? 1 : 2 }

    private var steps: [PerchSteps.Step] {
        switch model.setupStep {
        case .choosePlan:
            return [
                .init(id: 1, mark: .number(1), title: "Choose a plan", text: priceText),
                .init(id: 2, mark: .number(2), title: "Say yes once", text: AttributedString("\(model.device.system) asks if Phosphor may block. You only answer once.")),
                .init(id: 3, mark: .number(3), title: "Give it a few minutes", text: "The first start takes a little while. You don\u{2019}t have to wait here."),
            ]
        case .sayYes, .refused:
            return [
                .init(id: 1, mark: .done, title: "Plan chosen", text: AttributedString(model.plan?.summary(now: model.now) ?? "Your plan is active.")),
                .init(
                    id: 2, mark: .number(2), title: "Say yes once",
                    text: bold(model.device == .mac
                        ? "macOS will ask if Phosphor may filter what loads. Click **Allow**. If System Settings opens, turn Phosphor on there."
                        : "iOS will ask if Phosphor may filter what loads. Tap **Allow**."),
                    note: model.setupStep == .refused ? nil : bold("**It can** stop listed addresses from loading.\n**It can\u{2019}t** read pages or learn which sites you open.")
                ),
                .init(id: 3, mark: .number(3), title: "Give it a few minutes", text: "Then protection is on."),
            ]
        case .reminder:
            let days = FreeDays(end: model.plan?.end ?? model.now)
            let price = model.offers.first { $0.period == model.plan?.period }?.price
            return [
                // Not "Protection starts": this also comes after "Not now".
                .init(id: 1, mark: .lit, title: "Today", text: "You pay nothing."),
                .init(id: 2, mark: .unlit, title: days.reminder.dayText(from: model.now), text: "We remind you, if you allow notifications."),
                .init(id: 3, mark: .unlit, title: days.end.dayText(from: model.now), text: AttributedString("You pay\(price.map { " \($0)" } ?? ""), unless you cancelled.")),
            ]
        }
    }

    private var priceText: AttributedString? {
        if let summary = model.offers.summary { return AttributedString(summary) }
        return model.hasNoPrices ? "Yearly or monthly." : nil
    }

    private func bold(_ markdown: String) -> AttributedString {
        (try? AttributedString(markdown: markdown, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(markdown.replacing("**", with: ""))
    }

    // MARK: - Buttons

    @ViewBuilder
    private var actions: some View {
        switch model.setupStep {
        case .choosePlan:
            Button("Choose a plan") { model.showPaywall() }
                .buttonStyle(.phosphorMain)
                .keyboardShortcut(.defaultAction)
            notNow
        case .sayYes, .refused:
            Button(action: ask) {
                if isAsking {
                    BusyLabel()
                } else {
                    Text(model.setupStep == .refused ? "Ask again" : "Continue")
                }
            }
            .buttonStyle(.phosphorMain)
            .keyboardShortcut(.defaultAction)
            .disabled(isAsking)
            // iOS's question comes a few seconds after the tap and must not turn up on Home.
            notNow.disabled(isAsking).opacity(isAsking ? 0.4 : 1)
        case .reminder:
            Button("Remind me") { answerReminder(true) }
                .buttonStyle(.phosphorMain)
                .keyboardShortcut(.defaultAction)
            Button("No thanks") { answerReminder(false) }
                .buttonStyle(.phosphorLink)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
    }

    private var notNow: some View {
        Button("Not now") { Task { await model.declineSetup() } }
            .buttonStyle(.phosphorLink)
            // As the main button, so that it stays the smaller of the two.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    // MARK: - What happens

    private struct PlanKey: Equatable {
        let hasPlan: Bool
        let isPaywallOpen: Bool
    }

    /// Moves on once there is a plan and the paywall is out of the way, and back if it
    /// turns out there is none.
    private func followPlan() async {
        guard !model.isDemo || model.plan != nil, !model.isPaywallPresented else { return }
        switch model.setupStep {
        case .choosePlan where model.hasPlan:
            // The paywall is still sliding away, and the firefly's flight to the next step
            // is worth seeing.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, model.setupStep == .choosePlan else { return }
            model.setupStep = .sayYes
        case .sayYes where !model.hasPlan, .refused where !model.hasPlan: model.setupStep = .choosePlan
        default: break
        }
    }

    private func ask() {
        guard !isAsking else { return }
        isAsking = true
        Task {
            let outcome = await model.startProtection()
            isAsking = false
            switch outcome {
            case .starting, .running: await model.leaveSetup()
            case .refused: model.setupStep = .refused
            case .failed: hasFailed = true
            }
        }
    }

    private func answerReminder(_ wanted: Bool) {
        Task {
            if !model.isDemo { await FreeDaysReminder.setWanted(wanted) }
            model.finishSetup()
        }
    }
}

/// In a button while something is being carried out.
struct BusyLabel: View {
    var body: some View {
        HStack(spacing: Space.xs) {
            ProgressView().tint(.buttonText)
            Text("One moment")
        }
    }
}

// MARK: - Layout

/// A title and steps, with buttons pinned below them. In a low window the steps go beside
/// the title; in a large one everything stands together in the middle.
private struct StepsPage<Title: View, Steps: View, Actions: View>: View {
    @ViewBuilder let title: (PerchSteps.Size) -> Title
    @ViewBuilder let steps: (PerchSteps.Size) -> Steps
    @ViewBuilder let actions: Actions

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            if size.height < 500, size.width > size.height {
                if dynamicTypeSize.isAccessibilitySize { rolling(size) } else { sideways(size) }
            } else if size.width >= 600, size.height >= 800, !dynamicTypeSize.isAccessibilitySize {
                large
            } else {
                upright(size)
            }
        }
        .background(.page)
    }

    private func upright(_ size: CGSize) -> some View {
        // Stretched to the height there is; scrolls when that is not enough.
        ViewThatFits(in: .vertical) {
            column(size)
            ScrollView { column(size) }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Space.xs) { actions }
                .padding(.horizontal, Space.buttonEdge)
                .padding(.top, Space.xs)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .pinned(on: .page)
        }
    }

    private func column(_ size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            title(.regular)
            steps(size.height < 690 || size.width < 370 ? .small : .regular)
                .padding(.top, size.height < 690 ? 0 : Space.xxs)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.textEdge)
        .padding(.top, Space.xs)
        .padding(.bottom, Space.s)
        .frame(maxWidth: 560, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    /// Large text in a low window: pinned buttons would leave no room to read.
    private func rolling(_ size: CGSize) -> some View {
        ScrollView {
            column(size)
            VStack(spacing: Space.xs) { actions }
                .frame(maxWidth: 420)
                .padding(.bottom, Space.l)
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            title(.large)
            steps(.large)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: Space.xs) { actions }
                .padding(.top, Space.xs)
        }
        .frame(maxWidth: 600, alignment: .leading)
        .padding(.horizontal, Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sideways(_ size: CGSize) -> some View {
        HStack(alignment: .top, spacing: Space.xl) {
            VStack(alignment: .leading, spacing: Space.s) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.s) { title(.regular) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                VStack(spacing: Space.xs) { actions }
            }
            .padding(.vertical, Space.m)
            .frame(width: size.width * 0.4)
            ScrollView {
                steps(.small)
                    .padding(.vertical, Space.m)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            // The light around the firefly is wider than the stem.
            .scrollClipDisabled()
        }
        .padding(.horizontal, Space.m)
    }
}

extension PlanStatus {
    /// "Free until January 2."
    func summary(now: Date) -> String? { detail(now: now).map { "\($0)." } }

    /// "Free until January 2", "Renews January 2, 2028" or "Ends January 2".
    func detail(now: Date) -> String? {
        guard let end else { return nil }
        // The month and the day stay on one line.
        let day = end.dayText(from: now).replacing(" ", with: "\u{00A0}", maxReplacements: 1)
        if isFree { return "Free until \(day)" }
        return willRenew ? "Renews \(day)" : "Ends \(day)"
    }
}
