import Foundation

/// How long a pause lasts. Shared by the menu, the slide and VoiceOver.
public enum PauseLength: String, CaseIterable, Sendable, Identifiable {
    case fifteenMinutes
    case oneHour
    case restOfToday

    public var id: String { rawValue }

    /// "The rest of today", as in the menu.
    public var title: String {
        switch self {
        case .fifteenMinutes: "15 minutes"
        case .oneHour: "1 hour"
        case .restOfToday: "The rest of today"
        }
    }

    /// The giant word while the firefly is being slid down, after "Let go to pause for".
    public var slideWord: String {
        switch self {
        case .fifteenMinutes: "15 minutes."
        case .oneHour: "1 hour."
        case .restOfToday: "today."
        }
    }

    public func end(from now: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .fifteenMinutes: return now.addingTimeInterval(15 * 60)
        case .oneHour: return now.addingTimeInterval(60 * 60)
        case .restOfToday:
            let today = calendar.startOfDay(for: now)
            // Not 24 hours later: a day is 23 or 25 hours long when the clocks change.
            return calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86400)
        }
    }

    /// "until 10:41" or "until midnight tonight".
    public func untilText(from now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        if self == .restOfToday { return "until midnight tonight" }
        return "until \(PauseLength.clock(end(from: now, calendar: calendar), calendar: calendar, locale: locale))"
    }

    /// The time of day the way the reader's region writes it.
    public static func clock(_ date: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        date.formatted(Date.FormatStyle(
            date: .omitted, time: .shortened,
            locale: locale, calendar: calendar, timeZone: calendar.timeZone
        ))
    }
}

/// A pause the user chose a moment ago and can still undo. The filter is on until it is
/// applied, because starting it again takes minutes.
public struct PendingPause: Equatable, Sendable {
    public let length: PauseLength
    public let end: Date

    /// How long it can be undone.
    public static let undoTime: Duration = .seconds(4)

    public init(length: PauseLength, end: Date) {
        self.length = length
        self.end = end
    }
}
