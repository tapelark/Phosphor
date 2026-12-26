import Foundation

/// How the app talks about the four kinds of thing it blocks.
extension FilterCategory {
    /// The name on screen: "Dangerous sites".
    public var name: String {
        switch self {
        case .ads: "Ads"
        case .trackers: "Trackers"
        case .malware: "Dangerous sites"
        case .adultContent: "Adult sites"
        }
    }

    /// The name inside a sentence: "dangerous sites".
    public var nameInSentence: String { name.lowercased() }

    /// The line under the name while the switch is on.
    public var blockedLine: String {
        switch self {
        case .ads: "Banners, pop-ups and the companies that serve them."
        case .trackers: "Companies that follow you from site to site."
        case .malware: "Known for spreading harmful software."
        case .adultContent: "Known pornography sites."
        }
    }

    /// The line under the name while the switch is off, the same for every kind.
    public static let openLine = "Not blocked. These open as usual."

    /// Switching these off asks first.
    public var asksBeforeSwitchingOff: Bool { self == .malware || self == .adultContent }
}

/// "ads, trackers and adult sites".
func joined(_ parts: [String]) -> String {
    guard let last = parts.last, parts.count > 1 else { return parts.first ?? "" }
    return parts.dropLast().joined(separator: ", ") + " and " + last
}

extension AttributedString {
    /// Text that a view draws bold.
    static func strong(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        result.inlinePresentationIntent = .stronglyEmphasized
        return result
    }
}
