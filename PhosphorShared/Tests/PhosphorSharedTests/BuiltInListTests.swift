import Foundation
import Testing
@testable import PhosphorShared

/// A store in a temporary container, and a bundle with two built-in lists.
private struct Fixture {
    let root: URL
    let store: FilterListStore
    let loader: BundledListLoader
    let bundle: Bundle

    init(ads: [String] = ["ads.example.com", "both.example.com"]) throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let resources = root.appendingPathComponent("Resources.bundle")
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        let manifest = """
        [{"name": "Ads", "category": "ads", "filename": "ads.json",
          "sourceURL": "https://example.com/ads", "description": ""},
         {"name": "Adult", "category": "adultContent", "filename": "adult.json",
          "sourceURL": "https://example.com/adult", "description": ""}]
        """
        try Data(manifest.utf8).write(to: resources.appendingPathComponent("bundled-lists.json"))
        try JSONEncoder().encode(ads).write(to: resources.appendingPathComponent("ads.json"))
        try JSONEncoder().encode(["adult.example.com"])
            .write(to: resources.appendingPathComponent("adult.json"))
        bundle = try #require(Bundle(url: resources))
        store = FilterListStore(containerURL: root.appendingPathComponent("container"))
        loader = BundledListLoader(store: store)
    }

    func list(_ name: String) throws -> FilterList {
        try #require(try store.loadLists().first { $0.name == name })
    }

    func cleanUp() { try? FileManager.default.removeItem(at: root) }
}

// MARK: - Import

@Test func importReplacesRefreshedContentsAndKeepsTheSwitch() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    try fixture.loader.importBundledLists(from: fixture.bundle)

    // An earlier build refreshed the list from the web, which lost a domain and gained
    // one the server does not have. The user had also switched the list off.
    var ads = try fixture.list("Ads")
    ads.isEnabled = false
    try fixture.store.saveRules([FilterRule(url: "ads.example.com"), FilterRule(url: "new.example.com")], for: &ads)

    try fixture.loader.importBundledLists(from: fixture.bundle)

    let restored = try fixture.list("Ads")
    #expect(restored.id == ads.id)
    #expect(!restored.isEnabled)
    #expect(restored.ruleCount == 2)
    #expect(try Set(fixture.store.loadRules(for: restored).map(\.url)) == ["ads.example.com", "both.example.com"])
    #expect(try fixture.store.loadLists().count == 2)
}

@Test func importLeavesUnchangedListsAlone() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    try fixture.loader.importBundledLists(from: fixture.bundle)
    let before = try fixture.store.loadRules(for: fixture.list("Ads"))

    try fixture.loader.importBundledLists(from: fixture.bundle)

    #expect(try fixture.store.loadRules(for: fixture.list("Ads")) == before)
}

// MARK: - Retiring custom blocking

@Test func customListsAndManualBlocksAreRetired() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    try fixture.loader.importBundledLists(from: fixture.bundle)
    let blockedBefore = try Set(fixture.store.loadAllEnabledBlockRules())

    var custom = FilterList(name: "Mine", category: .ads, source: .remote(URL(string: "https://example.org/hosts")!))
    try fixture.store.saveRules([FilterRule(url: "custom.example.org")], for: &custom)
    var manual = FilterList(name: "Ads (Custom)", category: .ads, source: .manual)
    try fixture.store.saveRules([
        FilterRule(url: "manual.example.org"),
        FilterRule(url: "https://www.Both.example.com/page", action: .allow),
    ], for: &manual)

    try fixture.loader.retireCustomBlocking(from: fixture.bundle)

    #expect(try fixture.store.loadVisibleLists().map(\.name) == ["Ads", "Adult", FilterList.allowedDomainsName])
    #expect(try Set(fixture.store.loadAllEnabledBlockRules()) == blockedBefore.subtracting(["both.example.com"]))
    // Retired lists keep their rules for when the feature returns.
    #expect(try fixture.list("Mine").isRetired)
    #expect(try !fixture.list("Mine").isEnabled)
    #expect(try fixture.store.loadRules(for: fixture.list("Mine")).map(\.url) == ["custom.example.org"])
    #expect(try fixture.store.loadRules(for: fixture.list("Ads (Custom)")).count == 2)

    // Running it again changes nothing.
    let after = try fixture.store.loadLists().map(\.id)
    try fixture.loader.retireCustomBlocking(from: fixture.bundle)
    #expect(try fixture.store.loadLists().map(\.id) == after)
    #expect(try fixture.store.loadRules(for: fixture.list(FilterList.allowedDomainsName)).map(\.url) == ["both.example.com"])
}

@Test func retiringOnlyBlocksAddsNoAllowList() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    var manual = FilterList(name: "Ads (Custom)", category: .ads, source: .manual)
    try fixture.store.saveRules([FilterRule(url: "manual.example.org")], for: &manual)

    try fixture.loader.retireCustomBlocking(from: fixture.bundle)

    #expect(try fixture.store.loadVisibleLists().isEmpty)
}

@Test func listsSavedByEarlierBuildsAreNotRetired() throws {
    let json = """
    {"id": "6F9619FF-8B86-D011-B42D-00C04FC964FF", "name": "Ads", "category": "ads",
     "source": {"bundled": {}}, "isEnabled": true, "ruleCount": 1, "rulesFilename": "a.rules.json"}
    """
    #expect(try !JSONDecoder().decode(FilterList.self, from: Data(json.utf8)).isRetired)
}

// MARK: - Importing a configuration

@Test func importedConfigurationOnlySwitchesBuiltInLists() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    try fixture.loader.importBundledLists(from: fixture.bundle)
    try fixture.store.allowDomains(["both.example.com"])
    let before = try fixture.store.loadLists()

    // From another device: other identifiers, so its rule files do not exist here.
    let matched = try fixture.store.applyListStates(from: [
        FilterList(name: "Ads", category: .ads, source: .remote(URL(string: "https://example.com/ads")!), isEnabled: true),
        FilterList(name: "Adult", category: .adultContent, source: .remote(URL(string: "https://example.com/adult")!), isEnabled: false),
        FilterList(name: "Mine", category: .ads, source: .remote(URL(string: "https://example.org/hosts")!)),
        FilterList(name: "Ads (Custom)", category: .ads, source: .manual),
    ])

    #expect(matched == 2)
    let after = try fixture.store.loadLists()
    #expect(after.map(\.id) == before.map(\.id))
    #expect(after.map(\.isEnabled) == [true, false, true])
    #expect(try fixture.store.loadAllEnabledBlockRules() == ["ads.example.com"])
}

// MARK: - Allowed domains

@Test func allowedDomainIsLeftOutOfThePrefilter() throws {
    let fixture = try Fixture(ads: ["example.com", "www.example.com", "ads.example.com", "other.com"])
    defer { fixture.cleanUp() }
    try fixture.loader.importBundledLists(from: fixture.bundle)
    try fixture.store.allowDomains(["example.com"])
    try fixture.store.allowDomains(["example.com"])

    // Both spellings of the domain go. A subdomain with its own entry stays blocked.
    #expect(try Set(fixture.store.loadAllEnabledBlockRules()) == ["ads.example.com", "other.com", "adult.example.com"])
    #expect(try fixture.list(FilterList.allowedDomainsName).ruleCount == 1)

    let prefilters = PrefilterStore(containerURL: fixture.root.appendingPathComponent("container"))
    let metadata = try #require(try prefilters.rebuild(from: fixture.store))
    #expect(metadata.tag == BloomFilter.build(
        urls: ["ads.example.com", "adult.example.com", "apple.com/url-filter-test", "other.com"],
        falsePositiveRate: 0.001).tag)
}

@Test func allowingADomainSwitchesTheAllowListBackOn() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    try fixture.store.allowDomains(["one.com"])
    var list = try fixture.list(FilterList.allowedDomainsName)
    list.isEnabled = false
    try fixture.store.upsertList(list)

    try fixture.store.allowDomains(["two.com"])

    #expect(try fixture.list(FilterList.allowedDomainsName).isEnabled)
}

@Test(arguments: [
    ("example.com", "example.com"),
    ("  WWW.Example.com ", "example.com"),
    ("https://www.example.com/a?b=c", "example.com"),
    ("http://sub.example.com:8080", "sub.example.com"),
    ("example.com/path", "example.com"),
    ("example.com.", "example.com"),
    ("bücher.example", "xn--bcher-kva.example"),
])
func domainIsReadFromInput(input: String, expected: String) {
    #expect(DomainName.parse(input) == expected)
}

@Test(arguments: ["", "localhost", "not a domain", "https://", "a..com", "mailto:me"])
func inputWithoutADomainIsRejected(input: String) {
    #expect(DomainName.parse(input) == nil)
}
