import PhosphorShared
import UIKit

extension Device {
    @MainActor static let current: Device = {
        #if DEBUG
        if ScreenshotMode.isMac { return .mac }
        #endif
        // On a Mac the idiom of the iPad app is still `pad`.
        if ProcessInfo.processInfo.isiOSAppOnMac || ProcessInfo.processInfo.isMacCatalystApp { return .mac }
        return UIDevice.current.userInterfaceIdiom == .pad ? .iPad : .iPhone
    }()

    /// Where a plan is cancelled, to follow "cancel" or "Cancel".
    var whereToCancel: String {
        self == .mac
            ? "in the App Store under Account Settings > Subscriptions"
            : "in Settings > Apple Account > Subscriptions"
    }
}
