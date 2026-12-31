/// What Phosphor runs on, for sentences.
///
/// On a Mac it is the iPad app. The filter there covers Safari and apps that use Apple's
/// own networking. On iPhone and iPad other browsers are nearly always built on Safari's
/// engine; on a Mac, Chrome and Firefox are not, and the filter never sees what they load.
public enum Device: Sendable {
    case iPhone, iPad, mac

    public var name: String {
        switch self {
        case .iPhone: "iPhone"
        case .iPad: "iPad"
        case .mac: "Mac"
        }
    }

    /// The system that asks for permission and does the blocking.
    public var system: String { self == .mac ? "macOS" : "iOS" }

    /// The system's own settings.
    public var settings: String { self == .mac ? "System Settings" : "Settings" }
}
