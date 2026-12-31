import Foundation
import Testing
@testable import PhosphorShared

private let now = Date(timeIntervalSince1970: 1_798_278_060)

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private let us = Locale(identifier: "en_US")

/// A filter that runs with a plan and everything switched on.
private func facts(_ change: (inout ProtectionFacts) -> Void = { _ in }) -> ProtectionFacts {
    var facts = ProtectionFacts()
    facts.isConfigured = true
    facts.isEnabled = true
    facts.hasPlan = true
    facts.status = .running
    change(&facts)
    return facts
}

private func state(_ change: (inout ProtectionFacts) -> Void = { _ in }) -> ProtectionState {
    .resolve(facts(change), now: now)
}

private func text(_ state: ProtectionState, device: Device = .iPhone) -> String {
    // The time formatter puts a narrow no-break space before AM and PM.
    String(state.sentence(device: device, now: now, calendar: utc, locale: us).characters)
        .replacingOccurrences(of: "\u{202F}", with: " ")
}

private func bold(_ text: AttributedString) -> [String] {
    text.runs.filter { $0.inlinePresentationIntent == .stronglyEmphasized }
        .map { String(text[$0.range].characters) }
}

// MARK: - The order of checks

@Test func eachCheckWinsOverTheOnesAfterIt() {
    // Everything is wrong at once; taking the first reason away shows the next one.
    var all = facts {
        $0.isConfigured = false
        $0.hasPlan = false
        $0.isRefused = true
        $0.pendingPause = PendingPause(length: .oneHour, end: now.addingTimeInterval(3600))
        $0.pauseEnd = now.addingTimeInterval(60)
        $0.status = .starting
    }
    #expect(ProtectionState.resolve(all, now: now).kind == .notSetUp)
    all.isConfigured = true
    #expect(ProtectionState.resolve(all, now: now).kind == .planEnded)
    all.hasPlan = true
    #expect(ProtectionState.resolve(all, now: now).kind == .stuck)
    all.isRefused = false
    #expect(ProtectionState.resolve(all, now: now).kind == .pausing)
    all.pendingPause = nil
    #expect(ProtectionState.resolve(all, now: now).kind == .paused)
    all.pauseEnd = nil
    #expect(ProtectionState.resolve(all, now: now).kind == .starting)
    all.status = .running
    #expect(ProtectionState.resolve(all, now: now).kind == .on)
    all.isEnabled = false
    #expect(ProtectionState.resolve(all, now: now).kind == .off)
}

@Test func onlySaysOnWhenTheFilterRuns() {
    for status in [ProtectionFacts.FilterStatus.unknown, .invalid, .stopped, .starting, .stopping] {
        #expect(state { $0.status = status }.kind == .starting)
    }
    // A running status can linger for a moment after the filter is switched off.
    #expect(state { $0.isEnabled = false }.kind == .off)
    #expect(state().kind == .on)
}

@Test func nothingIsOnBeforeSetupOrWithoutAPlan() {
    #expect(ProtectionState.resolve(ProtectionFacts(), now: now) == .notSetUp(hasPlan: false))
    #expect(state { $0.isConfigured = false } == .notSetUp(hasPlan: true))
    #expect(state { $0.hasPlan = false; $0.planEnd = now } == .planEnded(on: now))
}

@Test func aFilterThatStaysInvalidCanBeStartedAgain() {
    // It reads invalid between attempts to start.
    #expect(state { $0.status = .invalid; $0.invalidSince = now.addingTimeInterval(-20) }
        == .starting(since: nil, isSlow: false))
    // It is switched on already, so "Turn it on in Settings" would be no help.
    let long = state { $0.status = .invalid; $0.invalidSince = now.addingTimeInterval(-61) }
    #expect(long == .starting(since: nil, isSlow: true))
    #expect(long.actions == [.startAgain])
    // A pause that has just run out: it reads invalid because it was switched off.
    #expect(state {
        $0.isEnabled = false
        $0.pauseEnd = now.addingTimeInterval(-1)
        $0.status = .invalid
        $0.invalidSince = now.addingTimeInterval(-600)
    } == .starting(since: nil, isSlow: false))
    // Switched off, it reads invalid for good, and that is fine.
    #expect(state {
        $0.isEnabled = false
        $0.status = .invalid
        $0.invalidSince = now.addingTimeInterval(-600)
    }.kind == .off)
}

@Test func aRefusalLeadsToSettingsOrAsksAgain() {
    let stuck = state { $0.isRefused = true; $0.status = .invalid }
    #expect(stuck == .stuck)
    #expect(stuck.actions == [.openSettings, .askAgain])
    #expect(stuck.actions.map(\.title) == ["Open Settings", "Ask again"])
    #expect(text(stuck) == "iOS isn\u{2019}t letting Phosphor block. Turn it on in Settings, then come back.")
    #expect(text(stuck, device: .mac) == "macOS isn\u{2019}t letting Phosphor block. Turn it on in System Settings, then come back.")
}

@Test func startingTurnsSlowAfterTenMinutes() {
    let quick = now.addingTimeInterval(-599)
    let slow = now.addingTimeInterval(-601)
    #expect(state { $0.status = .starting; $0.startingSince = quick } == .starting(since: quick, isSlow: false))
    #expect(state { $0.status = .stopped; $0.startingSince = slow } == .starting(since: slow, isSlow: true))
    #expect(state { $0.status = .starting } == .starting(since: nil, isSlow: false))
}

@Test func offlineMattersOnlyWhileTheFilterCannotStart() {
    #expect(state { $0.isOnline = false }.kind == .on)
    #expect(state { $0.isOnline = false; $0.status = .starting }.kind == .offline)
    #expect(state { $0.isOnline = false; $0.isEnabled = false }.kind == .off)
}

@Test func aPauseThatHasRunOutReadsAsStarting() {
    #expect(state { $0.isEnabled = false; $0.pauseEnd = now.addingTimeInterval(1) }.kind == .paused)
    #expect(state { $0.isEnabled = false; $0.pauseEnd = now.addingTimeInterval(-1) }.kind == .starting)
}

// MARK: - Words

@Test func wordsForEachState() {
    #expect(state().headline == "Protection is on")
    #expect(state { $0.status = .starting }.word == "starting.")
    #expect(state { $0.isRefused = true }.word == "stuck.")
    for state in [ProtectionState.off, .offline, .planEnded(on: nil), .notSetUp(hasPlan: true)] {
        #expect(state.word == "off.")
    }
}

@Test func theSentenceNamesWhatIsBlockedAndWhatIsNot() {
    #expect(text(state()) == "Blocking ads, trackers, dangerous sites and adult sites.")
    let some = state { $0.blocking = [.ads, .trackers, .malware] }
    #expect(text(some) == "Blocking ads, trackers and dangerous sites. Adult sites are not blocked.")
    #expect(bold(some.sentence()) == ["not"])
    #expect(text(state { $0.blocking = [.malware] })
        == "Blocking dangerous sites. Ads, trackers and adult sites are not blocked.")
    let none = state { $0.blocking = [] }
    #expect(text(none) == "But everything is switched off, so nothing is being blocked.")
    #expect(none.actions == [.chooseWhatToBlock])
    #expect(!none.canPause)
}

@Test func pauseWordsAndButtons() {
    let end = now.addingTimeInterval(17 * 60)
    let paused = ProtectionState.paused(until: end)
    #expect(text(paused) == "Nothing is blocked. Open Phosphor after \(clock(end)) to start it again.")
    #expect(bold(paused.sentence(calendar: utc, locale: us)).count == 1)
    #expect(paused.quietLine(now: now, locale: us) == "17 minutes left")
    #expect(paused.quietLine(now: end.addingTimeInterval(-5), locale: us) == "1 minute left")
    #expect(paused.actions == [.turnBackOn, .longer])

    let pending = PendingPause(length: .oneHour, end: now.addingTimeInterval(3600))
    #expect(text(.pausing(pending)) == "For 1 hour, until \(clock(pending.end)).")
    #expect(ProtectionState.pausing(pending).actions == [.undoPause])
}

private func clock(_ date: Date) -> String {
    PauseLength.clock(date, calendar: utc, locale: us).replacingOccurrences(of: "\u{202F}", with: " ")
}

@Test func aPauseForTheRestOfTheDayEndsAtMidnight() {
    let end = PauseLength.restOfToday.end(from: now)
    #expect(end == Calendar.current.startOfDay(for: end))
    #expect(end > now)
    let state = ProtectionState.paused(until: end)
    #expect(String(state.sentence().characters) == "Nothing is blocked. Open Phosphor tomorrow to start it again.")
    #expect(state.quietLine(now: now) == nil)
    // There is nothing longer to choose.
    #expect(state.actions == [.turnBackOn])
}

@Test func midnightIsRightWhenTheClocksChange() throws {
    var berlin = Calendar(identifier: .gregorian)
    berlin.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
    // The clocks go back on this day, which lasts 25 hours.
    let morning = try #require(berlin.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 1)))
    let end = PauseLength.restOfToday.end(from: morning, calendar: berlin)
    #expect(berlin.component(.day, from: end) == 26)
    #expect(berlin.component(.hour, from: end) == 0)
}

@Test func startingSaysHowLongItHasBeen() {
    func line(_ seconds: TimeInterval) -> String? {
        ProtectionState.starting(since: now.addingTimeInterval(-seconds), isSlow: false).quietLine(now: now, locale: us)
    }
    #expect(line(20) == "Less than a minute so far")
    #expect(line(65) == "1 minute so far")
    #expect(line(200) == "3 minutes so far")
    #expect(ProtectionState.starting(since: nil, isSlow: false).quietLine(now: now) == nil)
    // Nothing to press: starting cannot be cancelled.
    #expect(ProtectionState.starting(since: nil, isSlow: false).actions.isEmpty)
    #expect(ProtectionState.starting(since: nil, isSlow: true).actions == [.startAgain])
}

@Test func theLastSentencesFitTheCase() {
    #expect(text(.starting(since: nil, isSlow: true), device: .iPad).hasSuffix("restart your iPad."))
    let end = Date(timeIntervalSince1970: 1_798_900_000)
    #expect(text(.planEnded(on: end)) == "Your plan ended on January 2, so nothing is being blocked.")
    let aYearLater = ProtectionState.planEnded(on: end)
        .sentence(now: end.addingTimeInterval(360 * 86400), calendar: utc, locale: us)
    #expect(String(aYearLater.characters) == "Your plan ended on January 2, 2027, so nothing is being blocked.")
    #expect(text(.planEnded(on: nil)) == "Your plan ended, so nothing is being blocked.")
    #expect(text(.notSetUp(hasPlan: false)) == "Two steps left: choose a plan, then say yes once.")
    #expect(text(.notSetUp(hasPlan: true)) == "One step left: say yes once.")
}

@Test func aDayHasItsYearWhenTheNameAloneWouldMislead() throws {
    func day(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(utc.date(from: DateComponents(year: year, month: month, day: day, hour: 9)))
    }
    let today = try day(2026, 12, 26)
    // Free days and a monthly plan, over the turn of the year.
    #expect(try day(2027, 1, 2).dayText(from: today, calendar: utc, locale: us) == "January 2")
    #expect(try day(2027, 1, 26).dayText(from: today, calendar: utc, locale: us) == "January 26")
    // A yearly plan bought today.
    #expect(try day(2027, 12, 26).dayText(from: today, calendar: utc, locale: us) == "December 26, 2027")
    #expect(try day(2026, 1, 2).dayText(from: today, calendar: utc, locale: us) == "January 2, 2026")
}
