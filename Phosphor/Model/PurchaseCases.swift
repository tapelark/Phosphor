import Foundation

/// Where setup is. Kept in the model so that folding an iPad window does not start it over.
enum SetupStep: String, Sendable {
    case choosePlan
    case sayYes
    /// The user said no to iOS.
    case refused
    /// iOS said yes; the app offers a reminder, once.
    case reminder
}

/// How a purchase is going. All but the first two are alerts over the page. Whether there
/// are prices to show on it is apart from this: see `AppModel.hasNoPrices`.
enum PaywallCase: String, Sendable {
    case plans, buying
    case waiting, failed, unconfirmed, restored
    /// Nothing to restore.
    case none
    case restoreFailed = "restore-failed"
}
