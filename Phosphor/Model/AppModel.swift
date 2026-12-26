import Foundation
import NetworkExtension
import Observation
import os
import PhosphorShared
import UIKit

/// Everything the screens share: whether protection is on, what is blocked and allowed,
/// the site being checked, and what is open. It lives above the views, so folding an iPad
/// window into the iPhone layout and back loses nothing.
///
/// The work is done by the services the app has always had; this only calls them and
/// mirrors their results.
@Observable
@MainActor
final class AppModel {
    static let logger = Logger(subsystem: "com.nestclaw.phosphor", category: "AppModel")

    let subscription: SubscriptionManager
    let filter = FilterMonitor()
    let connection = Connection()
    let store = FilterListStore()
    /// Set while the app shows made-up data for screenshots. Services are left alone.
    let isDemo: Bool

    /// The time as far as the screens are concerned. Moves on every few seconds, which is
    /// what makes "17 minutes left" count down.
    var now = Date.now

    // MARK: Protection

    var pendingPause: PendingPause?
    var pauseEnd: Date?
    var pauseStart: Date?
    /// A tap on "Turn on" is being carried out.
    var isTurningOn = false
    @ObservationIgnored var undoTimer: Task<Void, Never>?

    private(set) var hasCheckedPlan = false
    private(set) var hasWaitedLongEnough = false
    /// Details of the active plan. Can be nil although `hasPlan` is true: before StoreKit
    /// has answered, and in development builds that only pretend to be subscribed.
    var plan: PlanStatus?
    private(set) var lastPlanEnd: Date?
    /// The plans on sale, yearly first. Empty until `loadOffers` has run.
    var offers: [PlanOffer] = []
    /// The App Store has been asked for them and did not answer.
    var hasNoPrices = false

    /// Replaces the real state in screenshots and in the debug menu.
    var demoState: ProtectionState?

    // MARK: Blocking

    /// The built-in lists and the allowed sites, without retired ones.
    var lists: [FilterList] = []
    /// The addresses the user always allows, the newest first.
    var allowedSites: [String] = []
    /// Kinds switched while the first import was still running, applied once it is done.
    var waitingSwitches: [FilterCategory: Bool] = [:]
    var isImporting = false
    var removedSite: RemovedSite?
    @ObservationIgnored var importTask: Task<Void, Never>?
    @ObservationIgnored var removalTimer: Task<Void, Never>?

    // MARK: Check a site

    var check = SiteCheckState()
    @ObservationIgnored var checkTask: Task<Void, Never>?

    // MARK: Navigation

    var stage: Stage
    var setupStep = SetupStep.choosePlan
    var paywallCase = PaywallCase.plans
    var chosenPeriod = PlanStatus.Period.yearly
    var tab = AppTab.home
    /// Shared by the Blocking tab and the panel on iPad.
    var blockingPath: [FilterCategory] = []
    var settingsPath: [SettingsRoute] = []
    var sheet: AppSheet?
    /// The full-screen check on iPhone. On iPad the field is always there.
    var isCheckPresented = false
    var isPaywallPresented = false
    /// Two panes side by side. Set by the shell.
    var isWide = false
    /// Goes up when something asks for the address field to be focused.
    var checkFocusRequests = 0
    /// "Not now" in setup means the paywall does not open by itself until the next launch.
    @ObservationIgnored var hasDeclinedSetup = false

    init(subscription: SubscriptionManager) {
        self.subscription = subscription
        isDemo = ScreenshotMode.isActive
        stage = UserDefaults.standard.bool(forKey: Self.onboardingKey) ? .main : .welcome
        if isDemo {
            applyDemo()
            return
        }
        if let end = FilterPause.endDate {
            pauseEnd = end
            pauseStart = UserDefaults.standard.object(forKey: Self.pauseStartKey) as? Date
        }
        importListsIfNeeded()
        reloadLists()
    }

    static let onboardingKey = "hasCompletedOnboarding"
    static let pauseStartKey = "pauseStartDate"

    // MARK: - State

    /// Whether there is enough to say anything. For a second at launch there may not be,
    /// and saying "off." first would be a false alarm. Only StoreKit can take long enough to
    /// go on without it. Without a reading of the filter Home would say that it was never
    /// set up, and setting up again removes one that works.
    var isReady: Bool { isDemo || (filter.hasSettled && (hasCheckedPlan || hasWaitedLongEnough)) }

    /// Before StoreKit has answered, the last decision about the plan stands.
    var hasPlan: Bool {
        if isDemo { return plan != nil }
        return hasCheckedPlan ? subscription.isSubscribed : !SubscriptionGate.isPausedForSubscription
    }

    var facts: ProtectionFacts {
        var facts = ProtectionFacts()
        facts.isConfigured = filter.isConfigured
        facts.isEnabled = filter.isEnabled || isTurningOn
        facts.status = filter.status
        facts.invalidSince = filter.invalidSince
        facts.isRefused = filter.isRefused
        facts.hasPlan = hasPlan
        facts.planEnd = lastPlanEnd
        facts.startingSince = filter.startingSince
        facts.pendingPause = pendingPause
        facts.pauseEnd = pauseEnd
        facts.isOnline = connection.isOnline
        facts.blocking = blocking
        return facts
    }

    /// The answer to "am I protected?".
    var state: ProtectionState { demoState ?? .resolve(facts, now: now) }

    /// "iPhone" or "iPad", for sentences.
    let deviceName = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"

    // MARK: - Lifecycle

    /// Call when the app becomes active.
    func becameActive() async {
        guard !isDemo else { return }
        now = .now
        filter.forgetOldReadings()
        await FilterPause.reconcile()
        // Before StoreKit, which can take seconds, and before a pause that is over is
        // forgotten: until the filter reads as switched on again, Home would say "off."
        await filter.refresh()
        pauseEnd = FilterPause.endDate
        await updatePlan()
        await SubscriptionGate.run()
        // A pause ends with the plan.
        pauseEnd = FilterPause.endDate
        await FilterParsing.updateSavedConfiguration()
        await FilterRefresher.restartIfStopped()
        await skipOnboardingIfFilterIsRunning()
        await FilterProbe.runIfRequested()
        await filter.refresh()
    }

    /// Call when the app leaves the foreground.
    func enteredBackground() {
        // The app may not run again before the undo time is over.
        if pendingPause != nil { applyPendingPause() }
        filter.enteredBackground()
    }

    /// Keeps the state current while the app is active. Runs until its task is cancelled.
    func keepCurrent() async {
        guard !isDemo else { return }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.filter.observe() }
            group.addTask { await self.connection.observe() }
            group.addTask { await self.tick() }
            group.addTask {
                try? await Task.sleep(for: .seconds(2.5))
                await self.stopWaiting()
            }
        }
    }

    private func stopWaiting() { hasWaitedLongEnough = true }

    private func tick() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(5))
            now = .now
            if let end = pauseEnd, end <= now {
                // The pause ran out while the app was open.
                await FilterPause.reconcile()
                await filter.refresh()
                pauseEnd = FilterPause.endDate
            }
            // The first reading can have fallen into a restart, and Home waits for one.
            if !filter.hasSettled { await filter.refresh() }
            // Status changes are announced, but a missed one would leave Home wrong.
            if filter.isEnabled, filter.status != .running { await filter.readStatus() }
        }
    }

    // MARK: - Plan

    func updatePlan() async {
        guard !isDemo else { return }
        await subscription.updateSubscriptionStatus()
        plan = await PlanStatus.current()
        lastPlanEnd = subscription.isSubscribed ? nil : await PlanStatus.lastEnd()
        hasCheckedPlan = true
    }

    /// Call when `subscription.isSubscribed` changes.
    func subscriptionChanged() async {
        guard !isDemo else { return }
        await SubscriptionGate.run()
        pauseEnd = FilterPause.endDate
        await updatePlan()
        await filter.refresh()
    }

    /// Loads the plans on offer. Sets `hasNoPrices` if the App Store does not answer.
    func loadOffers() async {
        guard !isDemo else { return }
        if offers.isEmpty { hasNoPrices = false }
        // Retry also when only one plan came back: a plan can be missing for a while
        // after it changes in App Store Connect.
        if subscription.yearlyProduct == nil || subscription.monthlyProduct == nil {
            await subscription.loadProducts()
        }
        var result: [PlanOffer] = []
        for product in [subscription.yearlyProduct, subscription.monthlyProduct].compactMap({ $0 }) {
            result.append(await PlanOffer(product))
        }
        offers = result
        hasNoPrices = result.isEmpty
    }

    // MARK: - Setup

    /// Asks iOS for permission and starts the filter. Returns as soon as the user has
    /// answered; the rest of the first start goes on in the background, and `state`
    /// follows it from "starting." to "on."
    func startProtection() async -> FilterSetup.Outcome {
        guard !isDemo else { return .starting }
        // The import writes the same file that setup reads.
        await importTask?.value
        pauseEnd = nil
        pendingPause = nil
        filter.isRefused = false
        return await withCheckedContinuation { continuation in
            var hasAnswered = false
            Task {
                let outcome = await FilterSetup.run {
                    hasAnswered = true
                    self.filter.configurationSaved()
                    continuation.resume(returning: .starting)
                }
                await self.filter.refresh()
                if !hasAnswered { continuation.resume(returning: outcome) }
            }
        }
    }

    /// Setup is re-entered by finding it unfinished. If the app is closed before the last
    /// screen is dismissed, the filter is on but setup would show again.
    private func skipOnboardingIfFilterIsRunning() async {
        guard stage == .welcome, !UserDefaults.standard.bool(forKey: Self.onboardingKey) else { return }
        let manager = NEURLFilterManager.shared
        guard (try? await manager.loadFromPreferences()) != nil, manager.isEnabled else { return }
        // The status reads as invalid for a moment after loading, so let it settle.
        // `starting` counts: a filter that is starting again, for example after an
        // update, has been set up all the same.
        for _ in 0..<6 {
            let status = await manager.status
            if status == .running || status == .starting {
                if stage == .welcome { finishSetup() }
                return
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }
}
