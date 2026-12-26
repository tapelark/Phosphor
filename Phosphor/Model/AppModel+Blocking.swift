import Foundation
import PhosphorShared

/// An allowed site that was just removed and can be put back for a few seconds.
struct RemovedSite: Equatable {
    let site: String
    fileprivate let rule: FilterRule
    fileprivate let index: Int
}

extension AppModel {
    // MARK: - Import

    /// Imports the built-in lists on a first launch or after an update changed them, and
    /// rebuilds a prefilter that is older than the lists.
    func importListsIfNeeded() {
        // Before the prefilter is looked at: this makes it out of date.
        _ = try? store.enableAllowedDomains()
        let loader = BundledListLoader(store: store)
        if !loader.hasImported {
            // Before any screen reads the lists, so none shows or saves one being retired.
            try? loader.retireCustomBlocking()
            isImporting = true
        } else if !PrefilterStore().isOutOfDate(for: store) {
            return
        }
        importTask = Task.detached(priority: .utility) {
            try? loader.importIfNeeded()
            await self.importFinished()
            // An update can bring new list contents; make the running filter pick them up.
            await FilterRefresher.listsChanged()
        }
    }

    /// The lists arrive one after the other over several seconds, and whatever a screen
    /// read before is out of date now.
    private func importFinished() {
        isImporting = false
        reloadLists()
        Self.logger.info("Import finished: \(self.lists.count) lists")
        let switches = waitingSwitches
        waitingSwitches = [:]
        for (kind, isOn) in switches { setBlocking(isOn, for: kind) }
    }

    func reloadLists() {
        do {
            lists = try store.loadVisibleLists()
            allowedSites = try lists.filter(\.isAllowList)
                .flatMap { try store.loadRules(for: $0) }
                .map(\.url)
                .reversed()
        } catch {
            Self.logger.error("Loading the lists failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Kinds of thing

    /// The kinds that are switched on.
    var blocking: Set<FilterCategory> { Set(FilterCategory.allCases.filter(isBlocking)) }

    /// A kind can hold two lists. It is on if any of them is.
    func isBlocking(_ kind: FilterCategory) -> Bool {
        if let waiting = waitingSwitches[kind] { return waiting }
        let own = blockingLists(of: kind)
        // A list that has not been imported yet will be switched on.
        if own.isEmpty { return isImporting }
        return own.contains(where: \.isEnabled)
    }

    /// Switches every list of a kind. Asking first, where that is needed, is up to the
    /// screen: see `FilterCategory.asksBeforeSwitchingOff`.
    func setBlocking(_ isOn: Bool, for kind: FilterCategory) {
        guard isOn != isBlocking(kind) else { return }
        if isImporting {
            waitingSwitches[kind] = isOn
            return
        }
        for list in blockingLists(of: kind) {
            guard let index = lists.firstIndex(where: { $0.id == list.id }) else { continue }
            lists[index].isEnabled = isOn
            guard !isDemo else { continue }
            try? store.upsertList(lists[index])
            FilterRefresher.listsChanged()
        }
        if isDemo {
            if case .on = demoState { demoState = .on(blocking: blocking) }
        } else {
            reloadLists()
        }
    }

    /// How many addresses the lists of a kind hold. Zero until the import has reached them.
    func addressCount(of kind: FilterCategory) -> Int {
        blockingLists(of: kind).reduce(0) { $0 + $1.ruleCount }
    }

    /// The lists of a kind. The allowed sites apply to every kind and are not among them.
    func blockingLists(of kind: FilterCategory) -> [FilterList] {
        lists.filter { $0.category == kind && !$0.isAllowList }
    }

    // MARK: - Allowed sites

    /// Allows a site, and the parents of it that a list names: those would go on blocking
    /// it. Returns the addresses that were added.
    @discardableResult
    func allow(_ site: String) async -> [String] {
        let listing = await isDemo ? [:] : SiteLookup.listing(for: site)
        let new = SiteAnswer.entriesToAllow(for: site, listing: listing).filter { !allowedSites.contains($0) }
        guard !new.isEmpty else { return [] }
        if isDemo {
            allowedSites.insert(contentsOf: new, at: 0)
            return new
        }
        await importTask?.value
        do {
            try store.allowDomains(new)
            FilterRefresher.listsChanged()
        } catch {
            Self.logger.error("Allowing a site failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
        reloadLists()
        return new
    }

    /// Stops allowing a site. `undoRemoval` puts it back for the next 5 seconds.
    func removeAllowed(_ site: String) {
        guard let position = allowedSites.firstIndex(of: site) else { return }
        removalTimer?.cancel()
        if isDemo {
            allowedSites.remove(at: position)
            removedSite = RemovedSite(site: site, rule: FilterRule(url: site, action: .allow), index: position)
        } else {
            removedSite = editAllowed { rules in
                guard let index = rules.firstIndex(where: { $0.url == site }) else { return nil }
                return RemovedSite(site: site, rule: rules.remove(at: index), index: index)
            }
        }
        removalTimer = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            removedSite = nil
        }
    }

    func undoRemoval() {
        guard let removed = removedSite else { return }
        removalTimer?.cancel()
        removedSite = nil
        if isDemo {
            allowedSites.insert(removed.site, at: min(removed.index, allowedSites.count))
            return
        }
        editAllowed { rules in
            guard !rules.contains(where: { $0.url == removed.site }) else { return }
            rules.insert(removed.rule, at: min(removed.index, rules.count))
        }
    }

    /// Takes several sites off the list at once, without an undo of its own.
    func stopAllowing(_ sites: [String]) {
        if isDemo {
            allowedSites.removeAll(where: sites.contains)
            return
        }
        editAllowed { $0.removeAll { sites.contains($0.url) } }
    }

    @discardableResult
    private func editAllowed<Result>(_ edit: (inout [FilterRule]) -> Result?) -> Result? {
        defer { reloadLists() }
        guard var list = lists.first(where: \.isAllowList) else { return nil }
        do {
            var rules = try store.loadRules(for: list)
            let result = edit(&rules)
            try store.saveRules(rules, for: &list)
            FilterRefresher.listsChanged()
            return result
        } catch {
            Self.logger.error("Changing the allowed sites failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}

// MARK: - Saving choices to a file

/// The file behind "Save to a file". Reads files from earlier builds, which name lists only.
struct ChoicesFile: Codable {
    var lists: [FilterList]
    var exportDate: Date
    var allowedSites: [String]?
}

extension AppModel {
    /// Writes the switches and allowed sites to a temporary file to share.
    func saveChoices() throws -> URL {
        let file = ChoicesFile(lists: lists.filter { !$0.isAllowList }, exportDate: .now, allowedSites: allowedSites)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Phosphor choices.json")
        try encoder.encode(file).write(to: url)
        return url
    }

    /// Applies a saved file and returns how many sites are now allowed, or nil if the file
    /// is not from Phosphor. The caller opens access to a file the user picked.
    func loadChoices(from url: URL) async -> Int? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: url),
              let file = try? decoder.decode(ChoicesFile.self, from: data)
        else { return nil }
        guard !isDemo else { return allowedSites.count }
        await importTask?.value
        do {
            guard try store.applyListStates(from: file.lists) > 0 else { return nil }
            // A file can be edited by hand, so its addresses are read like typed ones.
            try store.allowDomains((file.allowedSites ?? []).reversed().compactMap(DomainName.parse))
        } catch {
            Self.logger.error("Loading choices failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        FilterRefresher.listsChanged()
        reloadLists()
        return allowedSites.count
    }
}
