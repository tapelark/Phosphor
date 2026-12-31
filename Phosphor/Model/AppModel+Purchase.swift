import Foundation
import os
import PhosphorShared
import StoreKit
import SwiftUI

/// Buying and restoring. The paywall, Welcome and Settings show the result.
extension AppModel {
    private static let store = Logger(subsystem: "com.nestclaw.phosphor", category: "Paywall")

    /// Buys a plan. Returns what to tell the user, or nil once the plan is active. Nothing
    /// is said about a purchase the user cancelled: that is `plans` again.
    func buy(_ period: PlanStatus.Period, with purchase: PurchaseAction) async -> PaywallCase? {
        if isDemo {
            let isFree = offers.first { $0.period == period }?.freeDays != nil
            plan = PlanStatus(period: period, isFree: isFree, willRenew: true, end: FreeDays(length: 7, from: now).end)
            return nil
        }
        let product = period == .yearly ? subscription.yearlyProduct : subscription.monthlyProduct
        guard let product else { return .failed }
        do {
            switch try await purchase(product) {
            case .success(.verified(let transaction)):
                Self.store.notice("Purchase returned transaction \(transaction.id) for \(transaction.productID, privacy: .public), expires \(transaction.expirationDate?.description ?? "never", privacy: .public), revoked: \(transaction.revocationDate != nil)")
                await transaction.finish()
                await subscription.updateSubscriptionStatus()
                // StoreKit can report success with a transaction that grants nothing,
                // such as an earlier refunded one. Only go on once access is real.
                guard subscription.isSubscribed else { return .unconfirmed }
                await updatePlan()
                // The reminders need permission to notify. Setup asks first whether the
                // user wants the one before the free days end; iOS asks after that.
                let asksInSetup = plan?.isFree == true && (stage == .setup || !filter.isConfigured)
                if !asksInSetup { await SubscriptionReminders.requestAuthorization() }
                await SubscriptionGate.run()
                return nil
            case .success(.unverified(_, let error)):
                Self.store.error("Purchase unverified: \(error.localizedDescription, privacy: .public)")
                return .unconfirmed
            case .pending:
                return .waiting
            case .userCancelled:
                return .plans
            @unknown default:
                return .plans
            }
        } catch {
            Self.store.error("Purchase failed: \(error.localizedDescription, privacy: .public)")
            return .failed
        }
    }

    /// Looks for a plan bought earlier, or on another device.
    func restorePlan() async -> PaywallCase {
        if isDemo { return plan == nil ? .none : .restored }
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            // Closing the sign-in is not a problem to report.
            return .plans
        } catch {
            Self.store.error("Restore failed: \(error.localizedDescription, privacy: .public)")
            return .restoreFailed
        }
        await subscription.updateSubscriptionStatus()
        Self.store.notice("Purchases restored, subscribed: \(self.subscription.isSubscribed)")
        guard subscription.isSubscribed else { return .none }
        await updatePlan()
        await SubscriptionGate.run()
        return .restored
    }
}

// MARK: - What to tell the user

extension View {
    /// The system alerts about a purchase. Cases that are not one show nothing.
    ///
    /// Closing an alert sets `notice` back to `plans`. `goOn` is called when a restored
    /// plan has been acknowledged.
    func purchaseAlerts(
        _ notice: Binding<PaywallCase>,
        buyAgain: @escaping () -> Void = {},
        restore: @escaping () -> Void,
        goOn: @escaping () -> Void
    ) -> some View {
        modifier(PurchaseAlerts(notice: notice, buyAgain: buyAgain, restore: restore, goOn: goOn))
    }
}

private struct PurchaseAlerts: ViewModifier {
    @Binding var notice: PaywallCase
    let buyAgain: () -> Void
    let restore: () -> Void
    let goOn: () -> Void

    func body(content: Content) -> some View {
        content.alert(
            notice.alertTitle ?? "",
            isPresented: Binding(get: { notice.alertTitle != nil }, set: { if !$0, notice.alertTitle != nil { notice = .plans } }),
            presenting: notice
        ) { notice in
            switch notice {
            case .failed:
                Button("Try again", action: buyAgain)
                Button("Close", role: .cancel) {}
            case .unconfirmed:
                Button("Restore", action: restore)
                Button("Close", role: .cancel) {}
            case .restored:
                Button("Continue", action: goOn)
            case .restoreFailed:
                Button("Try again", action: restore)
                Button("Close", role: .cancel) {}
            default:
                Button("OK", role: .cancel) {}
            }
        } message: { notice in
            Text(notice.alertText)
        }
    }
}

private extension PaywallCase {
    var alertTitle: String? {
        switch self {
        case .plans, .buying: nil
        case .waiting: "Waiting for a yes."
        case .failed, .restoreFailed: "That didn\u{2019}t work."
        case .unconfirmed: "Not confirmed yet."
        case .restored: "Welcome back."
        case .none: "No plan found."
        }
    }

    @MainActor var alertText: String {
        switch self {
        case .plans, .buying: ""
        case .waiting: "Someone in your family has to approve this. Protection can start after that."
        case .failed: "The App Store didn\u{2019}t finish the purchase. Try again, or check your payment details in \(Device.current == .mac ? "the App Store" : "Settings")."
        case .unconfirmed: "If you were charged, \(Device.current == .mac ? "click" : "tap") Restore. If that doesn\u{2019}t help, write to support@phosphor.online."
        case .restored: "Your plan is active."
        case .none: "This Apple Account has no Phosphor plan. If you paid with another one, sign in with it in the App Store."
        case .restoreFailed: "The App Store didn\u{2019}t answer. Try again in a moment."
        }
    }
}
