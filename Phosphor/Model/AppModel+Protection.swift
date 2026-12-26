import Foundation
import NetworkExtension
import PhosphorShared
import UIKit

extension AppModel {
    /// Carries out the button of a state. `pause` and `longer` open a menu instead, which
    /// calls `pause(for:)`.
    func perform(_ action: ProtectionAction) {
        switch action {
        case .pause, .longer: break
        case .undoPause: undoPause()
        case .turnBackOn, .turnOn: turnOn()
        case .startAgain: startAgain()
        case .tryAgain: filter.isEnabled ? startAgain() : turnOn()
        case .openSettings:
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        case .askAgain:
            resumeSetup()
            setupStep = .refused
        case .seePlans: showPaywall()
        case .finishSettingUp: resumeSetup()
        case .chooseWhatToBlock: showBlocking()
        }
    }

    // MARK: - Pause

    /// Pauses after a few seconds in which `undoPause` takes it back. The filter keeps
    /// running until then, because starting it again takes minutes. A pause that is
    /// already on is made longer at once.
    func pause(for length: PauseLength) {
        let end = length.end(from: now)
        if case .paused = state {
            setPause(until: end)
            return
        }
        // While the undo time runs, choosing again changes the length.
        guard state.canPause || state.kind == .pausing else { return }
        pendingPause = PendingPause(length: length, end: end)
        if isDemo { demoState = .pausing(PendingPause(length: length, end: end)) }
        undoTimer?.cancel()
        undoTimer = Task {
            try? await Task.sleep(for: PendingPause.undoTime)
            guard !Task.isCancelled else { return }
            applyPendingPause()
        }
    }

    func undoPause() {
        undoTimer?.cancel()
        pendingPause = nil
        if isDemo { demoState = .on(blocking: blocking) }
    }

    func applyPendingPause() {
        guard let pending = pendingPause else { return }
        undoTimer?.cancel()
        pendingPause = nil
        setPause(until: pending.end)
    }

    /// How much of the pause is left, for the bar on the stem.
    var pauseShareLeft: CGFloat {
        guard case .paused(let end) = state else { return 0 }
        // A pause set by an earlier version has no start; an hour is a fair guess.
        let start = pauseStart ?? min(now, end.addingTimeInterval(-3600))
        let whole = end.timeIntervalSince(start)
        return whole > 0 ? min(max(end.timeIntervalSince(now) / whole, 0), 1) : 0
    }

    private func setPause(until end: Date) {
        pauseEnd = end
        pauseStart = now
        if isDemo {
            demoState = .paused(until: end)
            return
        }
        UserDefaults.standard.set(pauseStart, forKey: Self.pauseStartKey)
        // The user often goes straight to Safari, and the app must not be suspended
        // between deciding and saving.
        let background = UIApplication.shared.beginBackgroundTask(withName: "Pause URL filter")
        Task {
            do {
                try await FilterPause.pause(until: end)
                await PauseReminder.schedule(for: end)
            } catch {
                Self.logger.error("Pausing failed: \(error.localizedDescription, privacy: .public)")
                FilterPause.clear()
                pauseEnd = nil
            }
            await filter.refresh()
            UIApplication.shared.endBackgroundTask(background)
        }
    }

    // MARK: - Turning on

    /// Ends a pause, or switches a filter on that is off for another reason.
    func turnOn() {
        guard isDemo || subscription.isSubscribed else {
            showPaywall()
            return
        }
        undoTimer?.cancel()
        pendingPause = nil
        pauseEnd = nil
        if isDemo {
            demoState = .starting(since: now, isSlow: false)
            return
        }
        filter.isRefused = false
        isTurningOn = true
        Task {
            do {
                try await FilterPause.resume()
            } catch {
                Self.logger.error("Resuming failed: \(error.localizedDescription, privacy: .public)")
                if FilterSetup.isRefusal(error) { filter.isRefused = true }
            }
            await filter.refresh()
            isTurningOn = false
        }
    }

    /// Restarts a filter that has been starting for too long.
    private func startAgain() {
        if isDemo {
            demoState = .starting(since: now, isSlow: false)
            return
        }
        Task {
            filter.restartClock()
            await FilterRefresher.restartNow()
            filter.restartClock()
            await filter.refresh()
        }
    }
}
