import Foundation
import Testing
@testable import PhosphorShared

/// Writes `text` to a file, hands it to `body` and deletes it.
private func withFile<Result>(_ text: String, _ body: (URL) throws -> Result) throws -> Result {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
    try Data(text.utf8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    return try body(file)
}

/// The layout the lists ship in: one address a line.
private func list(_ entries: [String]) -> String {
    "[\n" + entries.map { "  \"\($0)\"" }.joined(separator: ",\n") + "\n]\n"
}

@Test func searchFindsTheAddressAndItsParents() throws {
    let entries = ["ads.fizzpop.example", "fizzpop.example", "mapleschool.example"]
    try withFile(list(entries)) { file in
        #expect(AddressSearch.entries(covering: "ads.fizzpop.example", in: file) == ["ads.fizzpop.example", "fizzpop.example"])
        // A parent covers everything below it, however deep.
        #expect(AddressSearch.entries(covering: "a.b.fizzpop.example", in: file) == ["fizzpop.example"])
        // It does not work the other way round: a list that names a child says nothing
        // about the parent.
        #expect(AddressSearch.entries(covering: "fizzpop.example", in: file) == ["fizzpop.example"])
        #expect(AddressSearch.entries(covering: "example.com", in: file).isEmpty)
    }
}

@Test func searchIsNotFooledByLookalikes() throws {
    let entries = ["zpop.example", "notfizzpop.example", "fizzpop.example.org", "fizzpop.exampl", "example"]
    try withFile(list(entries)) { file in
        #expect(AddressSearch.entries(covering: "ads.fizzpop.example", in: file).isEmpty)
    }
}

@Test func searchIgnoresWWWAndCapitals() throws {
    try withFile(list(["www.fizzpop.example", "Ads.SockDrawer.Example"])) { file in
        #expect(AddressSearch.entries(covering: "fizzpop.example", in: file) == ["fizzpop.example"])
        #expect(AddressSearch.entries(covering: "www.fizzpop.example", in: file) == ["fizzpop.example"])
        #expect(AddressSearch.entries(covering: "ads.sockdrawer.example", in: file) == ["ads.sockdrawer.example"])
    }
}

@Test func searchReadsAnyLayoutAndSurvivesABrokenFile() throws {
    try withFile(#"["a.example","fizzpop.example"]"#) { file in
        #expect(AddressSearch.entries(covering: "fizzpop.example", in: file) == ["fizzpop.example"])
    }
    for text in ["", "[]", "\"", "[\"fizzpop.exam"] {
        try withFile(text) { file in
            #expect(AddressSearch.entries(covering: "fizzpop.example", in: file).isEmpty)
        }
    }
    let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    #expect(AddressSearch.entries(covering: "fizzpop.example", in: missing).isEmpty)
}

/// The lists that ship with the app, if the tests run inside the repository.
private let shippedLists: [URL] = {
    let folder = URL(filePath: #filePath).deletingLastPathComponent()
        .appending(path: "../../../Phosphor/Resources/BundledLists").standardized
    let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    return files.filter { $0.pathExtension == "json" && $0.lastPathComponent != "bundled-lists.json" }
}()

/// The search reads the file without a JSON decoder. This holds it to what a decoder finds.
@Test(.enabled(if: !shippedLists.isEmpty)) func searchAgreesWithADecoderOnTheShippedLists() throws {
    for file in shippedLists {
        let entries = try JSONDecoder().decode([String].self, from: Data(contentsOf: file))
        #expect(entries.count > 100)
        let normalized = Set(entries.map(PrefilterStore.normalized))
        for site in [entries[0], entries[entries.count / 2], entries[entries.count - 1], "deep.down.\(entries[1])"] {
            let expected = SiteLookup.forms(of: PrefilterStore.normalized(site)).intersection(normalized).sorted()
            #expect(!expected.isEmpty)
            #expect(AddressSearch.entries(covering: site, in: file) == expected)
        }
        #expect(AddressSearch.entries(covering: "mapleschool.example", in: file).isEmpty)
    }
}
