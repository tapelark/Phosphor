import Foundation
import os
import UserNotifications

/// The three days that matter before the first payment.
struct FreeDays: Equatable {
    let end: Date
    /// When the reminder comes. `SubscriptionReminders` sends it 2 days before the end, or
    /// after five sevenths of a shorter period.
    let reminder: Date

    init(end: Date, length: Int = 7) {
        self.end = end
        reminder = end.addingTimeInterval(-min(2, Double(length) * 2 / 7) * 86400)
    }

    /// Free days that would start today.
    init(length: Int, from today: Date, calendar: Calendar = .current) {
        self.init(end: calendar.date(byAdding: .day, value: length, to: today) ?? today, length: length)
    }
}

/// "Before the free days end". Setup asks about it once and Settings has a switch.
@MainActor
enum FreeDaysReminder {
    private static let logger = Logger(subsystem: "com.nestclaw.phosphor", category: "Reminders")
    private static let wantedKey = "remindsBeforeFreeDaysEnd"
    private static let askedKey = "hasAskedAboutFreeDaysReminder"

    /// Whether the user wants it. True until they say no: without permission nothing is
    /// sent anyway, and whoever allowed notifications in an earlier version keeps it.
    static var isWanted: Bool { UserDefaults.standard.object(forKey: wantedKey) as? Bool ?? true }

    /// Whether setup should ask. Only once, only with free days that are still long enough
    /// for a reminder, and not when iOS already has an answer.
    static func shouldAsk(plan: PlanStatus?, now: Date) async -> Bool {
        guard let plan, plan.isFree, let end = plan.end, FreeDays(end: end).reminder > now,
              !UserDefaults.standard.bool(forKey: askedKey)
        else { return false }
        return await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined
    }

    /// Asks iOS for permission if it is needed. Returns whether the switch can stay on.
    @discardableResult
    static func setWanted(_ wanted: Bool) async -> Bool {
        UserDefaults.standard.set(true, forKey: askedKey)
        UserDefaults.standard.set(wanted, forKey: wantedKey)
        var isOn = wanted
        if wanted {
            await SubscriptionReminders.requestAuthorization()
            isOn = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized
        }
        await SubscriptionReminders.update(for: SubscriptionManager.currentEntitlement())
        logger.notice("Reminder before the free days end: \(isOn ? "on" : "off")")
        return isOn
    }
}
