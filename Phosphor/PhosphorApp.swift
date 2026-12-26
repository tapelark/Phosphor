import SwiftUI
import UserNotifications

@main
struct PhosphorApp: App {
    @State private var model = AppModel(subscription: SubscriptionManager())

    init() {
        UNUserNotificationCenter.current().delegate = SubscriptionReminders.presenter
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            Group {
                if ScreenshotMode.screen == .gallery {
                    DesignGallery(page: ScreenshotMode.state ?? "poses")
                } else {
                    RootView(model: model)
                }
            }
            .screenshotWindow()
            #else
            RootView(model: model)
            #endif
        }
        .commands { AppCommands(model: model) }
        .backgroundTask(.appRefresh(SubscriptionGate.refreshTaskID)) {
            await SubscriptionGate.run()
        }
    }
}
