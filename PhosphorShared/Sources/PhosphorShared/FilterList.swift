import Foundation

/// The origin of a filter list.
public enum FilterListSource: Codable, Sendable, Hashable {
    /// Bundled with the app.
    case bundled
    /// Fetched from a remote URL.
    case remote(URL)
    /// Manually created by the user.
    case manual
}

/// A named collection of filter rules.
public struct FilterList: Codable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var category: FilterCategory
    public var source: FilterListSource
    public var isEnabled: Bool
    public var lastUpdated: Date?
    public var ruleCount: Int
    /// Relative path within the shared container where the rules file is stored.
    /// Rules are stored separately from list metadata to keep memory low.
    public var rulesFilename: String
    /// Stored as an optional so that lists saved before it existed still decode.
    private var retired: Bool?

    /// Kept in storage but switched off and hidden. Custom lists and manual block entries
    /// are retired: blocking needs the PIR server to list the domain too, and the server
    /// only lists the built-in domains.
    public var isRetired: Bool {
        get { retired ?? false }
        set { retired = newValue ? true : nil }
    }

    /// Name of the list that holds the domains the user allows.
    public static let allowedDomainsName = "Allowed domains"

    /// Whether this list unblocks domains rather than blocking them. The app only lets
    /// the user add allowed domains by hand, so every visible manual list is one.
    public var isAllowList: Bool { source == .manual }

    public init(
        id: UUID = UUID(),
        name: String,
        category: FilterCategory,
        source: FilterListSource,
        isEnabled: Bool = true,
        lastUpdated: Date? = nil,
        ruleCount: Int = 0,
        rulesFilename: String? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.source = source
        self.isEnabled = isEnabled
        self.lastUpdated = lastUpdated
        self.ruleCount = ruleCount
        self.rulesFilename = rulesFilename ?? "\(id.uuidString).rules.json"
    }
}
