import Foundation
import os
import UserNotifications

/// "Your pause is over", for people who ask for it in Settings. iOS gives the app no way
/// to switch the filter back on by itself, so the notification asks to open the app.
@MainActor
enum PauseReminder {
    private static let logger = Logger(subsystem: "com.nestclaw.phosphor", category: "Reminders")
    nonisolated static let id = "pause-over"
    private static let enabledKey = "remindsWhenPauseIsOver"

    /// Off until it is switched on in Settings.
    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    /// Asks for permission the first time. Returns whether the switch can stay on.
    static func setEnabled(_ enabled: Bool) async -> Bool {
        guard enabled else {
            UserDefaults.standard.set(false, forKey: enabledKey)
            cancel()
            return false
        }
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        UserDefaults.standard.set(granted, forKey: enabledKey)
        if granted, let end = FilterPause.endDate { await schedule(for: end) }
        return granted
    }

    static func schedule(for end: Date) async {
        cancel()
        let interval = end.timeIntervalSinceNow
        guard isEnabled, interval > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Your pause is over"
        content.body = "Open Phosphor to turn protection back on."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        do {
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        } catch {
            logger.error("Scheduling the pause reminder failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    static func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}
