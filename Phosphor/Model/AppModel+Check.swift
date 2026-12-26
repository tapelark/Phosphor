import Foundation
import NetworkExtension
import PhosphorShared

/// The address being checked and its answer. One for the whole app, so that the answer
/// stays when an iPad window is folded. Never stored, never logged.
struct SiteCheckState: Equatable {
    /// What is in the field.
    var address = ""
    var answer: SiteAnswer?
    /// True once a lookup has taken long enough to say so.
    var isLooking = false
    /// The address being looked up.
    var site: String?
    /// What "Allow this site" added, for its undo.
    var justAllowed: [String] = []
}

extension AppModel {
    /// Looks up what is in the field. The answer arrives in `check.answer`.
    func startCheck() {
        checkTask?.cancel()
        check.justAllowed = []
        check.isLooking = false
        guard let site = DomainName.parse(check.address) else {
            check.site = nil
            check.answer = .notAnAddress
            return
        }
        check.site = site
        check.answer = nil
        checkTask = Task {
            // Most answers come at once, and a flash of "Looking." would only distract.
            let slow = Task {
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { check.isLooking = true }
            }
            let answer = await withTaskCancellationHandler { await lookUp(site) } onCancel: { slow.cancel() }
            slow.cancel()
            guard !Task.isCancelled else { return }
            check.isLooking = false
            check.answer = answer
        }
    }

    /// Empties the field and asks for it to be focused.
    func clearCheck() {
        checkTask?.cancel()
        check = SiteCheckState()
        checkFocusRequests += 1
    }

    /// Opens the check with an address filled in, for links such as "check it".
    func openCheck(address: String? = nil) {
        if let address {
            check = SiteCheckState()
            check.address = address
        }
        isCheckPresented = !isWide
        // The field is on the panel's first page.
        if isWide { blockingPath = [] }
        checkFocusRequests += 1
    }

    /// Carries out the button under an answer.
    func perform(_ action: SiteAction) {
        switch action {
        case .checkAnother: clearCheck()
        case .tryAgain: startCheck()
        case .protection(let action):
            // Setup and plans open over everything else.
            perform(action)
        case .block(let kinds):
            for kind in kinds { setBlocking(true, for: kind) }
            startCheck()
        case .allow:
            guard let site = check.site else { return }
            Task {
                let added = await allow(site)
                // The address can have changed since, and saving can fail.
                guard check.site == site, allowedSites.contains(site) else { return }
                // A second tap adds nothing and must not empty the undo.
                check.justAllowed += added
                check.answer = .justAllowed(site: site, also: check.justAllowed.filter { $0 != site })
            }
        case .undoAllow:
            stopAllowing(check.justAllowed)
            startCheck()
        case .blockAgain:
            guard let site = check.site else { return }
            Task {
                let listing = await isDemo ? [:] : SiteLookup.listing(for: site)
                stopAllowing(SiteAnswer.entriesToAllow(for: site, listing: listing))
                startCheck()
            }
        }
    }

    private func lookUp(_ site: String) async -> SiteAnswer {
        if isDemo { return demoAnswer(for: site) }
        async let listing = SiteLookup.listing(for: site)
        let verdict: SiteVerdict = filter.status == .running ? await Self.verdict(for: site) : .noAnswer
        return .resolve(
            site: site,
            verdict: verdict,
            listing: await listing,
            blocking: blocking,
            allowed: Set(allowedSites),
            protection: state,
            isOnline: connection.isOnline
        )
    }

    /// What iOS says about an address. It may have to ask the server, so there is a limit
    /// to how long this waits.
    private static func verdict(for site: String) async -> SiteVerdict {
        guard let url = URL(string: "https://\(site)/") else { return .noAnswer }
        let (answers, answer) = AsyncStream.makeStream(of: SiteVerdict.self)
        let question = Task {
            switch await NEURLFilter.verdict(for: url) {
            case .deny: answer.yield(.blocks)
            case .allow: answer.yield(.allows)
            case .unknown: answer.yield(.noAnswer)
            @unknown default: answer.yield(.noAnswer)
            }
        }
        let limit = Task {
            try? await Task.sleep(for: .seconds(10))
            answer.yield(.noAnswer)
        }
        defer {
            question.cancel()
            limit.cancel()
        }
        for await verdict in answers { return verdict }
        return .noAnswer
    }
}
