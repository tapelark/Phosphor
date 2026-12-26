import Foundation
import PhosphorShared

#if DEBUG
/// Made-up data for `ScreenshotMode`. The sites are made up too: `.example` belongs to
/// nobody.
extension AppModel {
    /// 26 December 2026, 9:41. The free days end on January 2.
    static let demoNow = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 9, minute: 41))!

    func applyDemo() {
        guard let screen = ScreenshotMode.screen else { return }
        let state = ScreenshotMode.state
        let calendar = Calendar.current
        now = Self.demoNow
        let trialEnd = calendar.date(byAdding: .day, value: 7, to: now)!

        lists = [
            FilterList(name: "Peter Lowe's Ad Servers", category: .ads, source: .bundled, ruleCount: 3_526),
            FilterList(name: "StevenBlack Unified Hosts", category: .ads, source: .bundled, ruleCount: 74_757),
            FilterList(name: "EasyPrivacy Domains", category: .trackers, source: .bundled, ruleCount: 42_556),
            FilterList(name: "URLhaus Malware", category: .malware, source: .bundled, ruleCount: 451),
            FilterList(name: "StevenBlack Adult", category: .adultContent, source: .bundled, ruleCount: 76_678),
        ]
        allowedSites = ["mapleschool.example", "dailyotter.example", "shop.moonsoup.example"]
        let isFree = state?.hasPrefix("no-trial") != true
        offers = [
            PlanOffer(id: SubscriptionManager.yearlyID, period: .yearly, price: "$12.99", pricePerMonth: "$1.08", freeDays: isFree ? 7 : nil),
            PlanOffer(id: SubscriptionManager.monthlyID, period: .monthly, price: "$1.99", pricePerMonth: nil, freeDays: isFree ? 7 : nil),
        ]
        plan = PlanStatus(period: .yearly, isFree: true, willRenew: true, end: trialEnd)
        stage = .main
        setProtection(screen == .home ? state : nil, trialEnd: trialEnd)

        switch screen {
        case .home, .gallery: break
        case .blocking:
            tab = .blocking
            switch state {
            case "some-off": switchOff([.adultContent])
            case "all-off": switchOff(Set(FilterCategory.allCases))
            case "empty": allowedSites = []
            case "removed": removeAllowed("mapleschool.example")
            default: break
            }
            demoState = .on(blocking: blocking)
        case .category:
            tab = .blocking
            blockingPath = [["ads": .ads, "dangerous": .malware, "adult": .adultContent][state ?? ""] ?? .trackers]
        case .allow:
            tab = .blocking
            sheet = .allowSite
        case .check:
            isCheckPresented = true
            applyDemoCheck(state)
        case .welcome:
            stage = .welcome
        case .setup:
            stage = .setup
            setupStep = switch state {
            case "yes": .sayYes
            case "refused": .refused
            case "reminder": .reminder
            default: .choosePlan
            }
            if setupStep == .choosePlan { plan = nil }
        case .paywall:
            plan = nil
            demoState = .notSetUp(hasPlan: false)
            isPaywallPresented = true
            chosenPeriod = state?.hasSuffix("monthly") == true ? .monthly : .yearly
            paywallCase = state.flatMap(PaywallCase.init) ?? .plans
            hasNoPrices = state == "missing"
            if hasNoPrices || state == "loading" { offers = [] }
        case .settings:
            tab = .settings
            switch state {
            case "renews":
                plan?.isFree = false
                plan?.end = calendar.date(byAdding: .year, value: 1, to: now)
            case "ends":
                plan?.isFree = false
                plan?.willRenew = false
            case "none":
                plan = nil
                demoState = .planEnded(on: trialEnd)
            default: break
            }
        case .how:
            tab = .settings
            settingsPath = [.howItWorks]
        case .credits:
            tab = .settings
            settingsPath = [.credits]
        }
    }

    /// `PHOSPHOR_STATE` for Home. Default: everything on.
    private func setProtection(_ name: String?, trialEnd: Date) {
        let inAnHour = PauseLength.oneHour.end(from: now)
        switch name {
        case "some-off":
            switchOff([.adultContent])
            demoState = .on(blocking: blocking)
        case "all-off":
            switchOff(Set(FilterCategory.allCases))
            demoState = .on(blocking: [])
        case "starting": demoState = .starting(since: now.addingTimeInterval(-70), isSlow: false)
        case "slow": demoState = .starting(since: now.addingTimeInterval(-700), isSlow: true)
        case "pausing": demoState = .pausing(PendingPause(length: .oneHour, end: inAnHour))
        case "paused":
            // 17 minutes left of an hour.
            pauseStart = now.addingTimeInterval(-43 * 60)
            demoState = .paused(until: now.addingTimeInterval(17 * 60))
        case "paused-day":
            pauseStart = now
            demoState = .paused(until: PauseLength.restOfToday.end(from: now))
        case "off": demoState = .off
        case "offline": demoState = .offline
        case "stuck": demoState = .stuck
        case "ended":
            plan = nil
            demoState = .planEnded(on: trialEnd)
        case "not-set-up":
            plan = nil
            demoState = .notSetUp(hasPlan: false)
        case "not-set-up-plan": demoState = .notSetUp(hasPlan: true)
        // "sliding" is on, with the firefly held at 1 hour: HomeScreen reads it.
        default: demoState = .on(blocking: blocking)
        }
    }

    private func switchOff(_ kinds: Set<FilterCategory>) {
        for index in lists.indices where kinds.contains(lists[index].category) { lists[index].isEnabled = false }
    }

    /// `PHOSPHOR_STATE` for Check a site. Default: blocked.
    private func applyDemoCheck(_ name: String?) {
        let ads = "ads.fizzpop.example"
        let answer: SiteAnswer? = switch name {
        case "empty", "looking": nil
        case "not-blocked": .notBlocked(site: "mapleschool.example", kinds: [])
        case "blocked-unknown": .blocked(site: ads, kinds: [])
        case "blocked-two": .blocked(site: "metrics.sockdrawer.example", kinds: [.ads, .trackers])
        case "blocked-adult": .blocked(site: "night.example", kinds: [.adultContent])
        case "disagree": .notBlocked(site: ads, kinds: [.ads])
        case "just-allowed": .justAllowed(site: ads, also: [])
        case "just-allowed-parent": .justAllowed(site: ads, also: ["fizzpop.example"])
        case "allowed": .alwaysAllowed(site: ads)
        case "kind-off": .kindSwitchedOff(site: "night.example", kinds: [.adultContent])
        case "not-now": .notNow(site: ads, kinds: [.ads], action: .turnBackOn)
        case "no-answer": .noAnswer(site: ads)
        case "offline": .offline(site: ads)
        case "invalid": .notAnAddress
        default: .blocked(site: ads, kinds: [.ads])
        }
        check.answer = answer
        check.site = name == "looking" ? "mapleschool.example" : answer?.site
        check.address = check.site ?? (name == "invalid" ? "my school" : "")
        check.isLooking = name == "looking"
        if name == "kind-off" { switchOff([.adultContent]) }
        if name == "not-now" { demoState = .paused(until: now.addingTimeInterval(17 * 60)) }
    }

    /// So that the check can be tried in the Simulator as well.
    func demoAnswer(for site: String) -> SiteAnswer {
        let listing: SiteListing = switch site {
        case let site where site.hasSuffix("fizzpop.example"): [.ads: [site]]
        case let site where site.hasSuffix("sockdrawer.example"): [.trackers: [site]]
        case "night.example": [.adultContent: [site]]
        default: [:]
        }
        let kinds = listing.keys.filter(blocking.contains)
        return .resolve(
            site: site,
            verdict: kinds.isEmpty || allowedSites.contains(site) ? .allows : .blocks,
            listing: listing, blocking: blocking, allowed: Set(allowedSites),
            protection: state, isOnline: true
        )
    }
}
#else
extension AppModel {
    func applyDemo() {}
    func demoAnswer(for site: String) -> SiteAnswer { .noAnswer(site: site) }
}
#endif
