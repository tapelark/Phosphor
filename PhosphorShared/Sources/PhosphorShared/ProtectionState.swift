import Foundation

/// Everything the app knows that bears on "am I protected?".
public struct ProtectionFacts: Equatable, Sendable {
    /// What iOS reports about the filter.
    public enum FilterStatus: Sendable {
        case unknown, invalid, stopped, starting, running, stopping
    }

    /// Setup has saved a filter configuration.
    public var isConfigured = false
    /// The configuration is switched on.
    public var isEnabled = false
    public var status = FilterStatus.unknown
    /// Since when the status has read `invalid` without a break.
    public var invalidSince: Date?
    /// iOS turned down the last attempt to switch the filter on.
    public var isRefused = false

    public var hasPlan = false
    /// When the last plan ran out, if there was one.
    public var planEnd: Date?

    /// When the filter began starting. Kept across launches.
    public var startingSince: Date?
    public var pendingPause: PendingPause?
    public var pauseEnd: Date?
    public var isOnline = true
    /// The kinds of thing that are switched on.
    public var blocking = Set(FilterCategory.allCases)

    public init() {}
}

/// The answer to "am I protected?". Every screen that says so reads it from here.
public enum ProtectionState: Equatable, Sendable {
    case notSetUp(hasPlan: Bool)
    case planEnded(on: Date?)
    /// iOS does not let the filter run.
    case stuck
    /// A pause was chosen and can still be undone. The filter is running.
    case pausing(PendingPause)
    case paused(until: Date)
    case starting(since: Date?, isSlow: Bool)
    /// Switched on, not running, and there is no connection to start it with.
    case offline
    case on(blocking: Set<FilterCategory>)
    case off

    /// After this long, starting is no longer normal and the app offers help.
    public static let slowAfter: TimeInterval = 10 * 60

    /// A filter that is starting reads `invalid` between attempts, which come every 10
    /// seconds or so. One that stays `invalid` this long gets nowhere by itself, and the
    /// app offers help without waiting any longer.
    public static let invalidAfter: TimeInterval = 60

    /// The first check that matches wins. The order matters: a filter without a plan can
    /// also be paused or stopped, and the plan is what the user has to know about.
    public static func resolve(_ facts: ProtectionFacts, now: Date) -> ProtectionState {
        guard facts.isConfigured else { return .notSetUp(hasPlan: facts.hasPlan) }
        guard facts.hasPlan else { return .planEnded(on: facts.planEnd) }
        // Only a refusal can be put right in Settings.
        if facts.isRefused { return .stuck }
        if let pending = facts.pendingPause { return .pausing(pending) }
        if let end = facts.pauseEnd, end > now { return .paused(until: end) }

        // Only iOS can say that the filter runs. Switched on is not enough.
        if facts.isEnabled, facts.status == .running { return .on(blocking: facts.blocking) }
        // A pause that has run out counts as starting: the app is about to switch the
        // filter back on.
        guard facts.isEnabled || facts.pauseEnd != nil else { return .off }
        guard facts.isOnline else { return .offline }
        return .starting(since: facts.startingSince, isSlow: isSlow(facts, now: now))
    }

    private static func isSlow(_ facts: ProtectionFacts, now: Date) -> Bool {
        if let since = facts.startingSince, now.timeIntervalSince(since) > slowAfter { return true }
        guard facts.isEnabled, facts.status == .invalid, let since = facts.invalidSince else { return false }
        return now.timeIntervalSince(since) > invalidAfter
    }

    /// The state without its details, for deciding when to announce or animate a change.
    public enum Kind: Hashable, Sendable {
        case notSetUp, planEnded, stuck, pausing, paused, starting, offline, on, off
    }

    public var kind: Kind {
        switch self {
        case .notSetUp: .notSetUp
        case .planEnded: .planEnded
        case .stuck: .stuck
        case .pausing: .pausing
        case .paused: .paused
        case .starting: .starting
        case .offline: .offline
        case .on: .on
        case .off: .off
        }
    }

    public var isOn: Bool { kind == .on }

    /// Pausing and switching wait until the filter runs.
    public var canPause: Bool {
        if case .on(let blocking) = self { return !blocking.isEmpty }
        return false
    }
}

// MARK: - Actions

public enum ProtectionAction: Hashable, Sendable {
    case pause, longer, undoPause, turnBackOn, turnOn, startAgain, tryAgain
    case openSettings, askAgain, seePlans, finishSettingUp, chooseWhatToBlock

    public var title: String {
        switch self {
        case .pause: "Pause"
        case .longer: "Longer"
        case .undoPause: "Undo"
        case .turnBackOn: "Turn back on"
        case .turnOn: "Turn on"
        case .startAgain: "Start again"
        case .tryAgain: "Try again"
        case .openSettings: "Open Settings"
        case .askAgain: "Ask again"
        case .seePlans: "See plans"
        case .finishSettingUp: "Finish setting up"
        case .chooseWhatToBlock: "Choose what to block"
        }
    }

    /// Drawn with the quiet button. These two open the pause menu.
    public var isQuiet: Bool { self == .pause || self == .longer }
}

extension ProtectionState {
    /// The buttons, the main one first. Empty while starting, which cannot be cancelled.
    public var actions: [ProtectionAction] {
        switch self {
        case .notSetUp: [.finishSettingUp]
        case .planEnded: [.seePlans]
        case .stuck: [.openSettings, .askAgain]
        case .pausing: [.undoPause]
        case .paused(let end):
            Self.isMidnight(end) ? [.turnBackOn] : [.turnBackOn, .longer]
        case .starting(_, let isSlow): isSlow ? [.startAgain] : []
        case .offline: [.tryAgain]
        case .on(let blocking): blocking.isEmpty ? [.chooseWhatToBlock] : [.pause]
        case .off: [.turnOn]
        }
    }

    /// A pause that ends at midnight is one for the rest of the day.
    static func isMidnight(_ date: Date, calendar: Calendar = .current) -> Bool {
        date == calendar.startOfDay(for: date)
    }
}

// MARK: - Words

extension ProtectionState {
    /// The line above the giant word. VoiceOver reads the two as one heading.
    public static let lead = "Protection is"

    /// The giant word.
    public var word: String {
        switch self {
        case .on: "on."
        case .starting: "starting."
        case .pausing: "pausing."
        case .paused: "paused."
        case .stuck: "stuck."
        case .off, .offline, .planEnded, .notSetUp: "off."
        }
    }

    /// "Protection is on", for VoiceOver and announcements.
    public var headline: String { "\(Self.lead) \(word.dropLast())" }

    /// The sentence under the word. `device` is "iPhone" or "iPad".
    public func sentence(
        device: String = "iPhone",
        now: Date = .now,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> AttributedString {
        switch self {
        case .on(let blocking):
            return Self.blockingSentence(blocking)
        case .starting(_, isSlow: false):
            return AttributedString("This can take a few minutes. You don\u{2019}t have to wait here.")
        case .starting(_, isSlow: true):
            return AttributedString("It\u{2019}s taking longer than usual. Check that you\u{2019}re online, then start again. If that doesn\u{2019}t help, restart your \(device).")
        case .pausing(let pause):
            let length = pause.length == .restOfToday ? "the rest of today" : pause.length.title
            let end = pause.length == .restOfToday
                ? "until midnight tonight"
                : "until \(PauseLength.clock(pause.end, calendar: calendar, locale: locale))"
            return AttributedString("For \(length), \(end).")
        case .paused(let end):
            if Self.isMidnight(end, calendar: calendar) {
                return AttributedString("Nothing is blocked. Open Phosphor ") + .strong("tomorrow")
                    + AttributedString(" to start it again.")
            }
            return AttributedString("Nothing is blocked. Open Phosphor after ")
                + .strong(PauseLength.clock(end, calendar: calendar, locale: locale))
                + AttributedString(" to start it again.")
        case .off:
            return AttributedString("Nothing is being blocked.")
        case .offline:
            return AttributedString("You\u{2019}re offline. Connect to the internet and protection can start.")
        case .stuck:
            return AttributedString("iOS isn\u{2019}t letting Phosphor block. Turn it on in Settings, then come back.")
        case .planEnded(let end):
            guard let end else { return AttributedString("Your plan ended, so nothing is being blocked.") }
            let day = end.dayText(from: now, calendar: calendar, locale: locale)
            return AttributedString("Your plan ended on \(day), so nothing is being blocked.")
        case .notSetUp(let hasPlan):
            return AttributedString(hasPlan
                ? "One step left: say yes once."
                : "Two steps left: choose a plan, then say yes once.")
        }
    }

    private static func blockingSentence(_ blocking: Set<FilterCategory>) -> AttributedString {
        let on = FilterCategory.allCases.filter(blocking.contains).map(\.nameInSentence)
        let off = FilterCategory.allCases.filter { !blocking.contains($0) }.map(\.nameInSentence)
        guard !on.isEmpty else {
            return AttributedString("But everything is switched off, so nothing is being blocked.")
        }
        let sentence = AttributedString("Blocking \(joined(on)).")
        guard !off.isEmpty else { return sentence }
        let open = joined(off)
        return sentence + AttributedString(" \(open.prefix(1).uppercased())\(open.dropFirst()) are ")
            + .strong("not") + AttributedString(" blocked.")
    }

    /// The quiet line: "17 minutes left" while paused, "1 minute so far" while starting.
    public func quietLine(now: Date, locale: Locale = .current) -> String? {
        switch self {
        case .paused(let end) where !Self.isMidnight(end):
            // Rounded up, so it never says 0 minutes while the pause is still on.
            let minutes = max(1, Int((end.timeIntervalSince(now) / 60).rounded(.up)))
            return "\(Self.minutes(minutes, locale: locale)) left"
        case .starting(let since?, isSlow: false):
            let minutes = Int(now.timeIntervalSince(since) / 60)
            return minutes < 1 ? "Less than a minute so far" : "\(Self.minutes(minutes, locale: locale)) so far"
        default:
            return nil
        }
    }

    private static func minutes(_ count: Int, locale: Locale) -> String {
        Duration.seconds(count * 60).formatted(
            .units(allowed: [.hours, .minutes], width: .wide).locale(locale)
        )
    }
}
