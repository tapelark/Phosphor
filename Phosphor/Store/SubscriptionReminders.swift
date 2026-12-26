import Foundation
import os
import PhosphorShared
import StoreKit
import UserNotifications

/// Local notifications ahead of a trial or subscription ending, so the user is never
/// charged by surprise and protection never stops without warning.
@MainActor
enum SubscriptionReminders {
    private static let logger = Logger(subsystem: "com.nestclaw.phosphor", category: "Reminders")

    private static let endingID = "subscription-ending"
    private static let pausedID = "protection-paused"

    private static let endedTitle = "Protection is off"
    private static let endedBody = "Your plan ended, so nothing is being blocked."

    /// How long before the end of a trial or subscription the first reminder comes:
    /// 2 days, or 2/7 of a shorter period. Real periods are a week or longer, so this
    /// only matters under StoreKit testing's accelerated time, where a trial lasts
    /// minutes and a fixed 2 days would always lie in the past.
    private static func leadTime(for transaction: Transaction, expiration: Date) -> TimeInterval {
        let period = expiration.timeIntervalSince(transaction.purchaseDate)
        return min(2 * 86400, period * 2 / 7)
    }

    private static var center: UNUserNotificationCenter { .current() }

    /// Shows Phosphor's notifications while the app is open too; by default iOS drops
    /// them silently, and a trial reminder should not vanish because the app was in front.
    /// The end of a pause is the exception: an open app switches the filter back on itself.
    static let presenter = ForegroundPresenter()

    final class ForegroundPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
        func userNotificationCenter(
            _ center: UNUserNotificationCenter,
            willPresent notification: UNNotification
        ) async -> UNNotificationPresentationOptions {
            notification.request.identifier == PauseReminder.id ? [] : [.banner, .list, .sound]
        }
    }

    /// Asked right after a purchase, when the reminder it enables makes sense.
    static func requestAuthorization() async {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            logger.notice("Notifications \(granted ? "allowed" : "declined")")
        } catch {
            logger.error("Notification authorization failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Replaces the scheduled reminders to match the current subscription.
    static func update(for entitlement: Transaction?) async {
        center.removePendingNotificationRequests(withIdentifiers: [endingID, pausedID])
        guard let entitlement, let expiration = entitlement.expirationDate else { return }

        let isTrial = entitlement.offer?.type == .introductory
            && entitlement.offer?.paymentMode == .freeTrial
        let willRenew = await willAutoRenew(entitlement)
        logger.notice("Planning reminders for \(entitlement.id): trial \(isTrial) (offer \(String(describing: entitlement.offer?.type), privacy: .public), \(String(describing: entitlement.offer?.paymentMode), privacy: .public)), renews \(willRenew), ends \(expiration.description, privacy: .public)")
        let reminderDate = expiration.addingTimeInterval(-leadTime(for: entitlement, expiration: expiration))
        let endDate = expiration.dayText(from: reminderDate)

        if willRenew {
            // A paid subscription that renews needs no reminder; a trial about to turn
            // into a charge does.
            guard isTrial, FreeDaysReminder.isWanted else { return }
            let price = await priceText(for: entitlement.productID)
            await schedule(
                endingID,
                at: reminderDate,
                title: "Your free days end in 2 days",
                body: "From \(endDate), \(price.map { "Phosphor is \($0)" } ?? "you pay for Phosphor"). To pay nothing, cancel today in Settings > Apple Account > Subscriptions."
            )
        } else {
            if !isTrial || FreeDaysReminder.isWanted {
                await schedule(
                    endingID,
                    at: reminderDate,
                    title: "Phosphor stops in 2 days",
                    body: "Blocking ends on \(endDate). Open Phosphor if you\u{2019}d like to keep it."
                )
            }
            await schedule(pausedID, at: expiration, title: endedTitle, body: endedBody)
        }
    }

    /// Sent when the app finds access gone and switches the filter off.
    static func notifyPaused() async {
        await schedule(pausedID, at: nil, title: endedTitle, body: endedBody)
    }

    // MARK: - Helpers

    private static func willAutoRenew(_ transaction: Transaction) async -> Bool {
        guard let status = await transaction.subscriptionStatus,
              case .verified(let renewal) = status.renewalInfo
        else { return true }
        return renewal.willAutoRenew
    }

    private static func priceText(for productID: String) async -> String? {
        guard let product = try? await Product.products(for: [productID]).first else { return nil }
        switch product.subscription?.subscriptionPeriod.unit {
        case .year: return "\(product.displayPrice) a year"
        case .month: return "\(product.displayPrice) a month"
        default: return product.displayPrice
        }
    }

    /// Schedules a notification for `date`, or delivers it now when `date` is nil.
    /// Dates already past are skipped.
    private static func schedule(_ id: String, at date: Date?, title: String, body: String) async {
        let trigger: UNNotificationTrigger?
        if let date {
            let interval = date.timeIntervalSinceNow
            guard interval > 1 else {
                logger.notice("Skipped \(id, privacy: .public): its time has passed")
                return
            }
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        } else {
            trigger = nil
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        do {
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            logger.notice("Scheduled \(id, privacy: .public) \(date.map { "for \($0.description)" } ?? "now", privacy: .public)")
        } catch {
            logger.error("Scheduling \(id, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
