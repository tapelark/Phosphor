import Foundation

/// What iOS says about one address.
public enum SiteVerdict: Sendable {
    case blocks, allows, noAnswer
}

/// The entries of the built-in lists that cover an address, by kind.
public typealias SiteListing = [FilterCategory: [String]]

/// Finds an address in the lists that ship with the app.
public enum SiteLookup {
    /// The address and every parent of it, which iOS looks up as well: a list that names
    /// `fizzpop.example` also blocks `ads.fizzpop.example`.
    static func forms(of site: String) -> Set<String> {
        let labels = site.split(separator: ".")
        guard labels.count >= 2 else { return [site] }
        return Set((0...(labels.count - 2)).map { labels[$0...].joined(separator: ".") })
    }

    /// Reads the bundled lists rather than the imported ones. They hold the same addresses,
    /// load many times faster and are there before the first import has finished.
    /// Nothing about the address is stored or logged.
    public static func listing(for site: String, in bundle: Bundle = .main) async -> SiteListing {
        await Task.detached(priority: .userInitiated) {
            var result: SiteListing = [:]
            for list in BundledListLoader.bundledLists(in: bundle) {
                let found = AddressSearch.entries(covering: site, in: list.url)
                if !found.isEmpty { result[list.category, default: []] += found }
            }
            return result
        }.value
    }
}

/// The result of "Check a site".
public enum SiteAnswer: Equatable, Sendable {
    /// `kinds` is empty when iOS blocks the address but no list on the device names it.
    case blocked(site: String, kinds: [FilterCategory])
    /// `kinds` are the lists that name it although iOS lets it load.
    case notBlocked(site: String, kinds: [FilterCategory])
    /// `also` are the parents of the site that had to be allowed with it.
    case justAllowed(site: String, also: [String])
    case alwaysAllowed(site: String)
    case kindSwitchedOff(site: String, kinds: [FilterCategory])
    /// On a list, but protection is not on.
    case notNow(site: String, kinds: [FilterCategory], action: ProtectionAction?)
    case noAnswer(site: String)
    case offline(site: String)
    case notAnAddress

    /// Where iOS and the lists disagree, iOS is right.
    public static func resolve(
        site: String,
        verdict: SiteVerdict,
        listing: SiteListing,
        blocking: Set<FilterCategory>,
        allowed: Set<String>,
        protection: ProtectionState,
        isOnline: Bool
    ) -> SiteAnswer {
        func kinds(where isIncluded: (FilterCategory, [String]) -> Bool) -> [FilterCategory] {
            FilterCategory.allCases.filter { kind in listing[kind].map { isIncluded(kind, $0) } ?? false }
        }
        let switchedOn = kinds { kind, _ in blocking.contains(kind) }
        // Allowing takes single entries out of the lists, so one that is left still blocks.
        let blockedBy = switchedOn.filter { !allowed.isSuperset(of: listing[$0] ?? []) }
        let switchedOff = kinds { kind, _ in !blocking.contains(kind) }
        let isAllowed = blockedBy.isEmpty && (!switchedOn.isEmpty || allowed.contains(site))

        // While a pause can still be undone the filter runs, and iOS knows best.
        let isRunning = protection.isOn || protection.kind == .pausing
        if isRunning, verdict == .noAnswer {
            return isOnline ? .noAnswer(site: site) : .offline(site: site)
        }
        if isRunning, verdict == .blocks {
            return .blocked(site: site, kinds: blockedBy)
        }
        if isAllowed { return .alwaysAllowed(site: site) }
        if !blockedBy.isEmpty {
            return isRunning
                ? .notBlocked(site: site, kinds: blockedBy)
                : .notNow(site: site, kinds: blockedBy, action: protection.actions.first)
        }
        if !switchedOff.isEmpty { return .kindSwitchedOff(site: site, kinds: switchedOff) }
        return .notBlocked(site: site, kinds: [])
    }

    /// What to add to the allowed sites so that `site` loads: itself, and the parents that
    /// a list names, because those would go on blocking it.
    public static func entriesToAllow(for site: String, listing: SiteListing) -> [String] {
        [site] + Set(listing.values.joined()).subtracting([site]).sorted()
    }
}

// MARK: - Words

public enum SiteAction: Equatable, Sendable {
    case allow, undoAllow, blockAgain, block([FilterCategory]), checkAnother, tryAgain
    /// The button Home shows for the current state, such as "Turn back on".
    case protection(ProtectionAction)

    public var title: String {
        switch self {
        case .allow: "Allow this site"
        case .undoAllow: "Undo"
        case .blockAgain: "Block it again"
        case .block(let kinds): "Block \(joined(kinds.map(\.nameInSentence)))"
        case .checkAnother: "Check another site"
        case .tryAgain: "Try again"
        case .protection(let action): action.title
        }
    }

    public var isQuiet: Bool { self == .checkAnother }
}

extension SiteAnswer {
    /// Under every answer.
    public static let privacyLine = "Phosphor keeps no record of what you check."

    public var site: String? {
        switch self {
        case .blocked(let site, _), .notBlocked(let site, _), .justAllowed(let site, _), .alwaysAllowed(let site),
             .kindSwitchedOff(let site, _), .notNow(let site, _, _), .noAnswer(let site), .offline(let site):
            site
        case .notAnAddress: nil
        }
    }

    public var word: String {
        switch self {
        case .blocked: "Blocked."
        case .notBlocked, .kindSwitchedOff: "Not blocked."
        case .justAllowed, .alwaysAllowed: "Allowed."
        case .notNow: "Not now."
        case .noAnswer, .offline: "Can\u{2019}t tell."
        case .notAnAddress: "Hm."
        }
    }

    /// On a Mac "Blocked." alone would be untrue: see `Device`.
    private static let onlyInSafari = "in Safari. Chrome and Firefox can still open it."

    /// The full explanation, for the iPhone screen.
    public func text(on device: Device) -> AttributedString {
        switch self {
        case .blocked(let site, let kinds):
            let place = device == .mac ? Self.onlyInSafari : "in Safari or in apps Phosphor covers."
            guard !kinds.isEmpty else {
                return .strong(site) + AttributedString(" won\u{2019}t load \(place)")
            }
            return .strong(site) + AttributedString(" is ") + Self.onTheList(kinds)
                + AttributedString(", so it won\u{2019}t load \(place)")
        case .notBlocked(let site, let kinds):
            guard kinds.isEmpty else {
                return .strong(site) + AttributedString(" is ") + Self.onTheList(kinds)
                    + AttributedString(", but \(device.system) lets it load right now.")
            }
            return .strong(site) + AttributedString(" isn\u{2019}t on any list you have on.")
        case .justAllowed(let site, _):
            return .strong(site) + AttributedString(" loads the next time you open Safari or the app.")
        case .alwaysAllowed(let site):
            return AttributedString("You always allow ") + .strong(site) + AttributedString(", so it loads.")
        case .kindSwitchedOff(let site, let kinds):
            return .strong(site) + AttributedString(" is ") + Self.onTheList(kinds)
                + AttributedString(", but you have that switched off.")
        case .notNow(let site, _, _):
            return .strong(site) + AttributedString(" will be blocked when protection is on. Right now it loads.")
        case .noAnswer:
            return AttributedString("\(device.system) didn\u{2019}t answer. Try again in a moment.")
        case .offline:
            return AttributedString("You\u{2019}re offline. Connect to the internet and try again.")
        case .notAnAddress:
            return AttributedString("That doesn\u{2019}t look like an address. Try something like example.com.")
        }
    }

    /// The quiet second paragraph on iPhone.
    public var hint: String? {
        switch self {
        case .blocked:
            "Need it? Allow it and it loads the next time you open Safari or the app."
        case .notBlocked(_, let kinds) where kinds.isEmpty:
            "Page still not right? Something else on it may be blocked. Pause and try again."
        case .notBlocked:
            "Changes can take a few minutes. Try again in a moment."
        case .justAllowed(_, let also) where !also.isEmpty:
            "This also allows \(joined(also)), because a list names \(also.count == 1 ? "it" : "them")."
        default: nil
        }
    }

    /// The same answer on one line, for the panel on iPad, where the address is in the
    /// field right above it.
    public func shortText(on device: Device) -> String {
        let place = device == .mac ? " \(Self.onlyInSafari)" : "."
        return switch self {
        case .blocked(_, let kinds):
            kinds.isEmpty
                ? "It won\u{2019}t load\(place)"
                : "It\u{2019}s \(String(Self.onTheList(kinds).characters)), so it won\u{2019}t load\(place)"
        case .notBlocked(_, let kinds):
            kinds.isEmpty
                ? "It isn\u{2019}t on any list you have on."
                : "It\u{2019}s \(String(Self.onTheList(kinds).characters)), but \(device.system) lets it load right now."
        case .justAllowed(_, let also):
            also.isEmpty
                ? "It loads the next time you open Safari or the app."
                : "It loads the next time you open Safari or the app. So \(also.count == 1 ? "does" : "do") \(joined(also))."
        case .alwaysAllowed: "You always allow it, so it loads."
        case .kindSwitchedOff(_, let kinds):
            "It\u{2019}s \(String(Self.onTheList(kinds).characters)), but you have that switched off."
        case .notNow: "It will be blocked when protection is on. Right now it loads."
        case .noAnswer, .offline, .notAnAddress: String(text(on: device).characters)
        }
    }

    public var action: SiteAction? {
        switch self {
        case .blocked: .allow
        case .notBlocked(_, let kinds): kinds.isEmpty ? .checkAnother : .tryAgain
        case .justAllowed: .undoAllow
        case .alwaysAllowed: .blockAgain
        case .kindSwitchedOff(_, let kinds): .block(kinds)
        case .notNow(_, _, let action): action.map(SiteAction.protection)
        case .noAnswer, .offline: .tryAgain
        case .notAnAddress: nil
        }
    }

    /// "on the **Ads** list", "on the **Ads** and **Trackers** lists".
    private static func onTheList(_ kinds: [FilterCategory]) -> AttributedString {
        var result = AttributedString("on the ")
        for (index, kind) in kinds.enumerated() {
            if index > 0 { result += AttributedString(index == kinds.count - 1 ? " and " : ", ") }
            result += .strong(kind.name)
        }
        return result + AttributedString(kinds.count > 1 ? " lists" : " list")
    }
}
