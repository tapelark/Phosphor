import Foundation

/// Reads a domain out of what someone types or pastes.
public enum DomainName {
    /// The host in `input`, in the form the filter lists use: lowercased, Punycode, and
    /// without a leading `www.`. Accepts a bare domain or a whole URL, whose path is
    /// dropped because the lists name hosts. Nil when there is no domain in it.
    public static func parse(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard var host = URLComponents(string: url)?.encodedHost?.lowercased() else { return nil }
        if host.hasSuffix(".") { host.removeLast() }
        host = PrefilterStore.normalized(host)

        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-_")
        guard labels.count >= 2,
              labels.allSatisfy({ !$0.isEmpty && $0.allSatisfy(allowed.contains) })
        else { return nil }
        return host
    }
}
