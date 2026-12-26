import Foundation

/// Looks for one address in the file of a list, without decoding the list.
///
/// The files hold up to 77,000 addresses each, and decoding one to find a single line
/// fills megabytes with strings. Here the file is mapped instead: the system reads it page
/// by page and can drop every page again, and only the matches are copied.
///
/// It still goes through the whole file, so call it off the main thread.
enum AddressSearch {
    /// The entries of a list that cover `site`: the address itself and the parents iOS
    /// looks up as well, without a leading `www.`, sorted.
    ///
    /// The file is a JSON array of host names. Those have no quotes or backslashes in them,
    /// so whatever stands between two quotes is an entry.
    static func entries(covering site: String, in file: URL) -> [String] {
        guard let data = try? Data(contentsOf: file, options: .alwaysMapped) else { return [] }
        // By length: nearly every entry can be passed over without comparing a letter.
        var wanted: [Int: [(spelling: [UInt8], form: String)]] = [:]
        for form in SiteLookup.forms(of: PrefilterStore.normalized(site)) {
            for spelling in [form, "www." + form] {
                wanted[spelling.utf8.count, default: []].append((Array(spelling.utf8), form))
            }
        }

        var found = Set<String>()
        data.withUnsafeBytes { bytes in
            var position = 0
            while let opening = nextQuote(in: bytes, from: position),
                  let closing = nextQuote(in: bytes, from: opening + 1) {
                if let candidates = wanted[closing - opening - 1] {
                    let entry = bytes[(opening + 1)..<closing]
                    for candidate in candidates where entry.lazy.map(lowercased).elementsEqual(candidate.spelling) {
                        found.insert(candidate.form)
                    }
                }
                position = closing + 1
            }
        }
        return found.sorted()
    }

    private static func nextQuote(in bytes: UnsafeRawBufferPointer, from position: Int) -> Int? {
        guard let base = bytes.baseAddress, position < bytes.count,
              let quote = memchr(base + position, Int32(UInt8(ascii: "\"")), bytes.count - position)
        else { return nil }
        return UnsafeRawPointer(quote) - base
    }

    private static func lowercased(_ byte: UInt8) -> UInt8 {
        UInt8(ascii: "A")...UInt8(ascii: "Z") ~= byte ? byte + 32 : byte
    }
}
