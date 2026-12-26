import Foundation

/// The pages the app opens in the browser.
enum WebPage {
    static let terms = URL(string: "https://phosphor.online/terms")!
    static let privacy = URL(string: "https://phosphor.online/privacy")!
    static let support = URL(string: "https://phosphor.online/support")!
    static let source = URL(string: "https://github.com/victorantos/Phosphor")!

    // Where the lists come from. Pages for people: the addresses in `bundled-lists.json`
    // open the raw lists.
    static let peterLowe = URL(string: "https://pgl.yoyo.org/adservers/")!
    static let stevenBlack = URL(string: "https://github.com/StevenBlack/hosts")!
    static let easyPrivacy = URL(string: "https://easylist.to/")!
    static let urlhaus = URL(string: "https://urlhaus.abuse.ch/")!
}
