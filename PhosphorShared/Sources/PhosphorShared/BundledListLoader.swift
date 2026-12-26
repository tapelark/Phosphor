import Foundation
import os

/// Metadata for a bundled filter list, matching the bundled-lists.json manifest.
struct BundledListManifestEntry: Codable, Sendable {
    let name: String
    let category: FilterCategory
    let filename: String
    let sourceURL: String
    let description: String
}

/// Loads bundled filter list JSON files and imports them into the FilterListStore
/// on first launch. Subsequent launches skip import unless a version bump occurs.
///
/// The lists only change with the app: the PIR server's database is built from the same
/// files, and a domain blocks only when both have it.
public final class BundledListLoader: Sendable {
    /// Increment this when bundled lists are updated to trigger a re-import, which
    /// replaces the contents of lists imported before.
    /// Version 4 restores lists that earlier builds could refresh from the web, and
    /// retires custom lists and manual block entries.
    public static let bundledListVersion = 4

    private static let versionKey = "bundledListVersion"
    private let store: FilterListStore
    private let logger = Logger(subsystem: "com.nestclaw.phosphor", category: "BundledListLoader")

    public init(store: FilterListStore) {
        self.store = store
    }

    /// Names of the lists that ship with the app. They are stored with a remote source,
    /// the page they come from, so the source alone does not identify them.
    public static func bundledListNames(in bundle: Bundle = .main) -> Set<String> {
        guard let url = bundle.url(forResource: "bundled-lists", withExtension: "json", subdirectory: "BundledLists")
                ?? bundle.url(forResource: "bundled-lists", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([BundledListManifestEntry].self, from: data)
        else { return [] }
        return Set(entries.map(\.name))
    }

    /// A list as it ships in the app.
    struct BundledList {
        let category: FilterCategory
        let url: URL
    }

    static func bundledLists(in bundle: Bundle) -> [BundledList] {
        func resource(_ name: String) -> URL? {
            bundle.url(forResource: name, withExtension: "json", subdirectory: "BundledLists")
                ?? bundle.url(forResource: name, withExtension: "json")
        }
        guard let manifest = resource("bundled-lists"),
              let data = try? Data(contentsOf: manifest),
              let entries = try? JSONDecoder().decode([BundledListManifestEntry].self, from: data)
        else { return [] }
        return entries.compactMap { entry in
            resource((entry.filename as NSString).deletingPathExtension)
                .map { BundledList(category: entry.category, url: $0) }
        }
    }

    /// Returns true if bundled lists have already been imported at the current version.
    public var hasImported: Bool {
        let stored = PhosphorConstants.sharedDefaults?.integer(forKey: Self.versionKey) ?? 0
        return stored >= Self.bundledListVersion
    }

    /// Import bundled lists from a resource bundle. Call on first launch.
    /// - Parameter bundle: The bundle containing `BundledLists/` resources.
    public func importIfNeeded(from bundle: Bundle = .main) throws {
        guard !hasImported else {
            logger.info("Bundled lists already imported (v\(Self.bundledListVersion))")
            return
        }
        let stored = PhosphorConstants.sharedDefaults?.integer(forKey: Self.versionKey) ?? 0
        try retireCustomBlocking(from: bundle)
        try importBundledLists(from: bundle)
        if stored == 1 {
            try enableAllBundledLists()
        }
        PhosphorConstants.sharedDefaults?.set(Self.bundledListVersion, forKey: Self.versionKey)
        logger.info("Bundled lists imported successfully")
    }

    /// Version 1 imported the adult content list switched off. Every bundled list is
    /// now on by default, so switch on the ones an earlier import left off.
    private func enableAllBundledLists() throws {
        let lists = try store.loadLists().map { list in
            var list = list
            if list.source != .manual, !list.isRetired {
                list.isEnabled = true
            }
            return list
        }
        try store.saveLists(lists)
        logger.info("Enabled all bundled filter lists")
    }

    /// Retires custom lists and manual entries from earlier builds. They stay in storage,
    /// switched off and hidden. Domains the user allowed by hand still work without the
    /// server, so those move to the list of allowed domains.
    ///
    /// Quick, unlike the import, so the app runs it before showing any list.
    public func retireCustomBlocking(from bundle: Bundle = .main) throws {
        let builtInNames = Self.bundledListNames(in: bundle)
        guard !builtInNames.isEmpty else { return }

        var lists = try store.loadLists()
        var allowed: [String] = []
        var retiredCount = 0
        for index in lists.indices where !lists[index].isRetired {
            let list = lists[index]
            switch list.source {
            case .bundled:
                continue
            case .remote:
                guard !builtInNames.contains(list.name) else { continue }
            case .manual:
                guard list.name != FilterList.allowedDomainsName else { continue }
                if list.isEnabled {
                    allowed += try store.loadRules(for: list)
                        .filter { $0.action == .allow }
                        .compactMap { DomainName.parse($0.url) }
                }
            }
            lists[index].isEnabled = false
            lists[index].isRetired = true
            retiredCount += 1
        }
        guard retiredCount > 0 else { return }
        try store.saveLists(lists)
        try store.allowDomains(allowed)
        logger.info("Retired \(retiredCount) custom list(s), kept \(allowed.count) allowed domain(s)")
    }

    func importBundledLists(from bundle: Bundle) throws {
        guard let manifestURL = bundle.url(
            forResource: "bundled-lists",
            withExtension: "json",
            subdirectory: "BundledLists"
        ) else {
            // Try without subdirectory (flat resource bundle)
            guard let flatURL = bundle.url(forResource: "bundled-lists", withExtension: "json") else {
                logger.warning("bundled-lists.json not found in bundle")
                return
            }
            try importFromManifest(at: flatURL, bundle: bundle, subdirectory: nil)
            return
        }
        try importFromManifest(at: manifestURL, bundle: bundle, subdirectory: "BundledLists")
    }

    private func importFromManifest(at url: URL, bundle: Bundle, subdirectory: String?) throws {
        let data = try Data(contentsOf: url)
        let entries = try JSONDecoder().decode([BundledListManifestEntry].self, from: data)

        var importedCount = 0
        for entry in entries {
            let resourceName = (entry.filename as NSString).deletingPathExtension
            let resourceExt = (entry.filename as NSString).pathExtension

            guard let domainsURL = bundle.url(
                forResource: resourceName,
                withExtension: resourceExt,
                subdirectory: subdirectory
            ) ?? bundle.url(forResource: resourceName, withExtension: resourceExt) else {
                logger.warning("Missing bundled list file: \(entry.filename)")
                continue
            }

            let domainsData = try Data(contentsOf: domainsURL)
            let domains = try JSONDecoder().decode([String].self, from: domainsData)

            // A list imported before gets the new contents but stays switched on or off
            // as the user left it.
            if var existing = try existingList(named: entry.name) {
                let current = try store.loadRules(for: existing).map(\.url)
                guard Set(current) != Set(domains) else { continue }
                // Read again: the user can switch the list while its rules are compared.
                existing = try existingList(named: entry.name) ?? existing
                try store.saveRules(domains.map { FilterRule(url: $0) }, for: &existing)
                importedCount += 1
                logger.info("Replaced the contents of '\(entry.name)' with \(domains.count) domains")
                continue
            }

            let sourceURL = URL(string: entry.sourceURL)
            let source: FilterListSource = sourceURL.map { .remote($0) } ?? .bundled

            var list = FilterList(
                name: entry.name,
                category: entry.category,
                source: source,
                isEnabled: true,
                lastUpdated: .now,
                ruleCount: domains.count
            )

            let rules = domains.map { FilterRule(url: $0) }
            try store.saveRules(rules, for: &list)
            importedCount += 1

            logger.info("Imported \(domains.count) domains for '\(entry.name)'")
        }

        logger.info("Imported \(importedCount) bundled filter list(s)")
    }

    private func existingList(named name: String) throws -> FilterList? {
        try store.loadLists().first { $0.name == name && !$0.isAllowList && !$0.isRetired }
    }
}
