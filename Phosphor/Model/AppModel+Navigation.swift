import Foundation
import PhosphorShared

/// What fills the window.
enum Stage: Hashable {
    case welcome, setup, main
}

enum AppTab: Hashable {
    case home, blocking, settings
}

/// Pages pushed inside Settings.
enum SettingsRoute: Hashable {
    case howItWorks, credits, licence(Licence)
}

enum AppSheet: String, Identifiable {
    /// Allow a site.
    case allowSite
    /// Settings on iPad, where it is not a tab.
    case settings

    var id: String { rawValue }
}

extension AppModel {
    func showBlocking(_ kind: FilterCategory? = nil) {
        blockingPath = kind.map { [$0] } ?? []
        if !isWide { tab = .blocking }
    }

    func showSettings(_ route: SettingsRoute? = nil) {
        settingsPath = route.map { [$0] } ?? []
        if isWide { sheet = .settings } else { tab = .settings }
    }

    /// Whether a menu command may open something. With a sheet on top it would only come up
    /// once that is closed, when nobody is asking for it any more.
    var canOpenMore: Bool { stage == .main && sheet == nil && !isPaywallPresented }

    // MARK: - Paywall

    func showPaywall() {
        paywallCase = .plans
        if offers.isEmpty { hasNoPrices = false }
        isPaywallPresented = true
    }

    /// The paywall opens over whatever is on top. SwiftUI can only present from there.
    enum Layer { case window, sheet, check }

    var topLayer: Layer {
        if isCheckPresented { return .check }
        return sheet == nil ? .window : .sheet
    }

    /// Call when Home first appears. An app without a plan opens on the paywall, which can
    /// always be closed, except right after the user said "Not now" in setup.
    func openPaywallWithoutPlan() async {
        guard !isDemo, !hasDeclinedSetup else { return }
        await updatePlan()
        if !subscription.isSubscribed, stage == .main { showPaywall() }
    }

    /// After a purchase the app switches a paused filter back on by itself. One that was
    /// never set up still needs the setup screen.
    func paywallClosed() async {
        guard !isDemo, subscription.isSubscribed else { return }
        await subscriptionChanged()
        if stage == .main, !filter.isConfigured { resumeSetup() }
    }

    // MARK: - Welcome and setup

    func beginSetup() {
        setupStep = hasPlan ? .sayYes : .choosePlan
        stage = .setup
    }

    /// From Home's "Finish setting up".
    func resumeSetup() {
        isCheckPresented = false
        sheet = nil
        setupStep = hasPlan ? .sayYes : .choosePlan
        stage = .setup
    }

    /// From Settings' "Show setup again".
    func showWelcomeAgain() {
        sheet = nil
        stage = .welcome
    }

    /// iOS has said yes, or the filter turned out to be running already.
    func finishSetup() {
        UserDefaults.standard.set(true, forKey: Self.onboardingKey)
        tab = .home
        stage = .main
    }

    /// Leaves setup, by way of the reminder if there is one to offer. The free days run, and
    /// end in a payment, whether the user said yes to iOS or "Not now".
    func leaveSetup() async {
        if await FreeDaysReminder.shouldAsk(plan: plan, now: now) {
            setupStep = .reminder
        } else {
            finishSetup()
        }
    }

    /// "Not now".
    func declineSetup() async {
        hasDeclinedSetup = true
        await leaveSetup()
    }

    // MARK: - Folding

    /// Call when the window crosses the width at which the panes fold. What was open stays
    /// open in the other layout's place for it.
    func foldChanged(isWide: Bool) {
        guard isWide != self.isWide else { return }
        self.isWide = isWide
        if isWide {
            // The field and its answer are in the panel now.
            isCheckPresented = false
            if tab == .settings {
                sheet = .settings
                tab = .home
            }
        } else {
            if !blockingPath.isEmpty { tab = .blocking }
            if sheet == .settings {
                sheet = nil
                tab = .settings
            } else if check.answer != nil || check.isLooking {
                isCheckPresented = true
            }
        }
    }
}
