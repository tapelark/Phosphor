import Foundation

/// Categories of URL filter lists.
public enum FilterCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case ads
    case trackers
    case malware
    case adultContent

    public var id: String { rawValue }
}
