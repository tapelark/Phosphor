import Foundation

/// Opens one screen with made-up data, for screenshots and for looking at states the
/// Simulator cannot reach: it has no filter and no App Store. Debug builds only; release
/// builds always return nil.
///
/// Launch with `PHOSPHOR_SCREENSHOT` set to a `Screen` and, if wanted, `PHOSPHOR_STATE`
/// set to one of the names listed there, `paused`, `paused,landscape`, `paused,mac` (the
/// words for a Mac) or `paused,375x667`, which draws the app in a window of that size. With two sizes the window
/// goes back and forth between them, to try folding. `PHOSPHOR_MOTION=1` lets the firefly blink and
/// breathe, which is otherwise off so that pictures come out the same every time.
enum ScreenshotMode {
    enum Screen: String, CaseIterable {
        /// States: see `AppModel.demoProtection`.
        case home
        /// States: `some-off`, `all-off`, `empty` (nothing allowed), `removed` (with its undo).
        case blocking
        /// States: `ads`, `trackers`, `dangerous`, `adult`.
        case category
        case allow
        /// States: see `AppModel.demoCheck`.
        case check
        case welcome
        /// States: `plan`, `yes`, `refused`, `reminder`; `no-trial` for the first step
        /// without free days.
        case setup
        /// States: the names of `PaywallCase`; `loading`, `missing`; `yearly`, `monthly`,
        /// `no-trial-yearly`, `no-trial-monthly`.
        case paywall
        /// States: `renews`, `ends`, `none`.
        case settings
        case how
        case credits
        /// The parts of the design. States: `poses`, `parts`, `type`.
        case gallery

        /// What the screens were called before.
        init?(name: String) {
            switch name {
            case "dashboard": self = .home
            case "lists": self = .blocking
            default: self.init(rawValue: name)
            }
        }
    }

    static var screen: Screen? {
        #if DEBUG
        environment("PHOSPHOR_SCREENSHOT").map { Screen(name: $0) ?? .home }
        #else
        nil
        #endif
    }

    static var state: String? {
        #if DEBUG
        options.first { $0 != "landscape" && $0 != "mac" && size(from: $0) == nil }
        #else
        nil
        #endif
    }

    static var isActive: Bool { screen != nil }

    /// Nothing moves by itself.
    static var isStill: Bool {
        #if DEBUG
        isActive && environment("PHOSPHOR_MOTION") == nil
        #else
        false
        #endif
    }

    #if DEBUG
    static var isLandscape: Bool { options.contains("landscape") }

    /// The words for a Mac, where the app cannot be tried without its filter and a plan.
    static var isMac: Bool { options.contains("mac") }

    static var windowSizes: [CGSize] { options.compactMap(size) }

    private static func size(from option: String) -> CGSize? {
        let sides = option.split(separator: "x").compactMap { Double($0) }
        return sides.count == 2 ? CGSize(width: sides[0], height: sides[1]) : nil
    }

    private static var options: [String] {
        (environment("PHOSPHOR_STATE") ?? "").split(separator: ",").map(String.init)
    }

    private static func environment(_ name: String) -> String? {
        let value = ProcessInfo.processInfo.environment[name]
        return value?.isEmpty == false ? value : nil
    }
    #endif
}
