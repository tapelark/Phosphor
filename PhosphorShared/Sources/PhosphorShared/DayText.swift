import Foundation

extension Date {
    /// "January 2", or "January 2, 2028" when it is not the January 2 closest to `now`. The
    /// day a yearly plan renews has the same name as the day it was bought, and without the
    /// year it reads as a second payment today.
    public func dayText(from now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let day = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).month(.wide).day()
        let isFar = abs(timeIntervalSince(now)) > 180 * 86400
        return formatted(isFar ? day.year() : day)
    }
}
