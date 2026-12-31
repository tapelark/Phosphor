import Foundation
import Testing
@testable import PhosphorShared

private let everything = Set(FilterCategory.allCases)
private let on = ProtectionState.on(blocking: everything)

private func answer(
    _ site: String = "ads.fizzpop.example",
    verdict: SiteVerdict = .allows,
    listing: SiteListing = [:],
    blocking: Set<FilterCategory> = everything,
    allowed: Set<String> = [],
    protection: ProtectionState = on,
    isOnline: Bool = true
) -> SiteAnswer {
    .resolve(
        site: site, verdict: verdict, listing: listing, blocking: blocking,
        allowed: allowed, protection: protection, isOnline: isOnline
    )
}

private let onAds: SiteListing = [.ads: ["ads.fizzpop.example"]]

@Test func aBlockedSiteNamesItsLists() {
    let one = answer(verdict: .blocks, listing: onAds)
    #expect(one == .blocked(site: "ads.fizzpop.example", kinds: [.ads]))
    #expect(String(one.text(on: .iPhone).characters)
        == "ads.fizzpop.example is on the Ads list, so it won\u{2019}t load in Safari or in apps Phosphor covers.")
    #expect(one.action == .allow)

    let two = answer(verdict: .blocks, listing: [.trackers: ["fizzpop.example"], .ads: ["ads.fizzpop.example"]])
    #expect(two.shortText(on: .iPad) == "It\u{2019}s on the Ads and Trackers lists, so it won\u{2019}t load.")

    // About 1 in 1,000 addresses is blocked without being on a list.
    #expect(answer(verdict: .blocks) == .blocked(site: "ads.fizzpop.example", kinds: []))
}

@Test func onAMacAnAnswerIsAboutSafariOnly() {
    let limit = "Chrome and Firefox can still open it."
    let listed = answer(verdict: .blocks, listing: onAds)
    #expect(String(listed.text(on: .mac).characters)
        == "ads.fizzpop.example is on the Ads list, so it won\u{2019}t load in Safari. \(limit)")
    #expect(listed.shortText(on: .mac) == "It\u{2019}s on the Ads list, so it won\u{2019}t load in Safari. \(limit)")
    #expect(answer(verdict: .blocks).shortText(on: .mac) == "It won\u{2019}t load in Safari. \(limit)")
    #expect(SiteAnswer.noAnswer(site: "fizzpop.example").shortText(on: .mac).hasPrefix("macOS didn\u{2019}t answer."))
}

@Test func iOSIsRightWhereTheListsDisagree() {
    #expect(answer(verdict: .allows, listing: onAds) == .notBlocked(site: "ads.fizzpop.example", kinds: [.ads]))
    // Switched off a moment ago, and the filter has not caught up.
    #expect(answer(verdict: .blocks, listing: onAds, blocking: []) == .blocked(site: "ads.fizzpop.example", kinds: []))
    #expect(answer() == .notBlocked(site: "ads.fizzpop.example", kinds: []))
}

@Test func allowedSitesAndSwitchedOffKinds() {
    #expect(answer(listing: onAds, allowed: ["ads.fizzpop.example"]) == .alwaysAllowed(site: "ads.fizzpop.example"))
    #expect(answer(listing: onAds, blocking: [.trackers])
        == .kindSwitchedOff(site: "ads.fizzpop.example", kinds: [.ads]))
    // Allowing the address does not help while a list names its parent.
    let both: SiteListing = [.ads: ["ads.fizzpop.example", "fizzpop.example"]]
    #expect(answer(verdict: .blocks, listing: both, allowed: ["ads.fizzpop.example"])
        == .blocked(site: "ads.fizzpop.example", kinds: [.ads]))
    #expect(SiteAnswer.entriesToAllow(for: "ads.fizzpop.example", listing: both)
        == ["ads.fizzpop.example", "fizzpop.example"])
    #expect(SiteAnswer.entriesToAllow(for: "mapleschool.example", listing: [:]) == ["mapleschool.example"])
}

@Test func allowingAlsoNamesTheParents() {
    let alone = SiteAnswer.justAllowed(site: "ads.fizzpop.example", also: [])
    #expect(alone.hint == nil)
    #expect(alone.shortText(on: .iPad) == "It loads the next time you open Safari or the app.")
    let withParent = SiteAnswer.justAllowed(site: "ads.fizzpop.example", also: ["fizzpop.example"])
    #expect(withParent.hint == "This also allows fizzpop.example, because a list names it.")
    #expect(withParent.shortText(on: .iPad) == "It loads the next time you open Safari or the app. So does fizzpop.example.")
    #expect(withParent.action == .undoAllow)
}

@Test func withoutProtectionTheListsAnswer() {
    let paused = ProtectionState.paused(until: Date(timeIntervalSince1970: 1_800_000_060))
    #expect(answer(verdict: .noAnswer, listing: onAds, protection: paused)
        == .notNow(site: "ads.fizzpop.example", kinds: [.ads], action: .turnBackOn))
    #expect(answer(listing: onAds, protection: .planEnded(on: nil)).action == .protection(.seePlans))
    // Starting cannot be hurried, so there is no button.
    #expect(answer(listing: onAds, protection: .starting(since: nil, isSlow: false)).action == nil)
    #expect(answer(verdict: .noAnswer, protection: .off) == .notBlocked(site: "ads.fizzpop.example", kinds: []))
}

@Test func noAnswerDependsOnTheConnection() {
    #expect(answer(verdict: .noAnswer) == .noAnswer(site: "ads.fizzpop.example"))
    #expect(answer(verdict: .noAnswer, isOnline: false) == .offline(site: "ads.fizzpop.example"))
}

@Test func lookupReadsTheBundledLists() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).bundle")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let manifest = """
    [{"name": "A", "category": "ads", "filename": "a.json", "sourceURL": "https://a.example", "description": ""},
     {"name": "B", "category": "ads", "filename": "b.json", "sourceURL": "https://b.example", "description": ""},
     {"name": "C", "category": "adultContent", "filename": "c.json", "sourceURL": "https://c.example", "description": ""}]
    """
    try Data(manifest.utf8).write(to: root.appendingPathComponent("bundled-lists.json"))
    try JSONEncoder().encode(["fizzpop.example"]).write(to: root.appendingPathComponent("a.json"))
    try JSONEncoder().encode(["ads.fizzpop.example"]).write(to: root.appendingPathComponent("b.json"))
    try JSONEncoder().encode(["night.example"]).write(to: root.appendingPathComponent("c.json"))
    let bundle = try #require(Bundle(url: root))

    #expect(await SiteLookup.listing(for: "ads.fizzpop.example", in: bundle)
        == [.ads: ["fizzpop.example", "ads.fizzpop.example"]])
    #expect(await SiteLookup.listing(for: "mapleschool.example", in: bundle).isEmpty)
}
