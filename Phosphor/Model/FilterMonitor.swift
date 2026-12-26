import Foundation
import NetworkExtension
import Observation
import os
import PhosphorShared

/// Mirrors what iOS reports about the URL filter into something views can observe.
@Observable
@MainActor
final class FilterMonitor {
    private static let logger = Logger(subsystem: "com.nestclaw.phosphor", category: "FilterMonitor")

    private(set) var isConfigured = false
    private(set) var isEnabled = false
    private(set) var status = ProtectionFacts.FilterStatus.unknown
    private(set) var invalidSince: Date?
    /// iOS turned down the last attempt to switch the filter on.
    var isRefused = false
    /// The app has been in the background since, and the user may have allowed the filter in
    /// Settings. The next reading decides.
    @ObservationIgnored private var isRefusalOld = false

    /// The first reading can be trusted. Until then nothing should be said about it.
    private(set) var hasSettled = false

    /// When the app first saw the filter starting, kept across launches so Home can say
    /// how long it has been. Cleared once it runs or is switched off.
    private(set) var startingSince: Date? {
        didSet { UserDefaults.standard.set(startingSince, forKey: Self.startingSinceKey) }
    }
    private static let startingSinceKey = "filterStartingSince"

    init() {
        startingSince = UserDefaults.standard.object(forKey: Self.startingSinceKey) as? Date
    }

    /// Reads the saved configuration and the status.
    func refresh() async {
        // Loading in the middle of a restart would undo the switch it is about to save.
        guard !FilterRefresher.isRestarting else { return await readStatus() }
        let manager = NEURLFilterManager.shared
        do {
            try await manager.loadFromPreferences()
        } catch {
            Self.logger.error("Loading the filter failed: \(error.localizedDescription, privacy: .public)")
            hasSettled = true
            return
        }
        isConfigured = manager.pirServerURL != nil
        await readStatus()

        let reason = await manager.lastDisconnectError
        if manager.isEnabled, status != .running, status != .starting, reason == .configurationPermissionDenied {
            isRefused = true
        } else if isRefusalOld {
            isRefused = false
        }
        isRefusalOld = false
        Self.logger.info("Filter status: \(String(describing: self.status), privacy: .public), enabled: \(self.isEnabled), last error: \(reason.map { String(describing: $0) } ?? "none", privacy: .public)")

        if !hasSettled, isEnabled, status == .invalid || status == .unknown {
            // The status reads as invalid for a moment after loading.
            try? await Task.sleep(for: .milliseconds(800))
            await readStatus()
        }
        hasSettled = true
    }

    /// Setup has stored a configuration, and goes on starting it for a minute or more.
    /// Home opens in the meantime and must not ask to finish setting up.
    func configurationSaved() {
        isConfigured = true
        isEnabled = true
        hasSettled = true
        restartClock()
    }

    /// Reads only the status, which is cheap enough to do often.
    func readStatus() async {
        apply(await NEURLFilterManager.shared.status)
    }

    /// Follows the status for as long as the calling task runs. The filter can take
    /// minutes to go from starting to running.
    func observe() async {
        for await status in NEURLFilterManager.shared.handleStatusChange() {
            apply(status)
        }
    }

    /// Call when the app leaves the foreground.
    func enteredBackground() { isRefusalOld = isRefused }

    /// Forgets readings from before the app was in the background: an `invalid` from an
    /// hour ago says nothing about how long it has read that now.
    func forgetOldReadings() {
        invalidSince = nil
    }

    /// Starts the wait over, for a restart the user asked for.
    func restartClock() {
        startingSince = isEnabled ? .now : nil
        invalidSince = nil
        isRefused = false
    }

    private func apply(_ newStatus: NEURLFilterManager.Status) {
        // A restart switches the filter off for a second or two on its way back on.
        isEnabled = NEURLFilterManager.shared.isEnabled || FilterRefresher.isRestarting
        status = switch newStatus {
        case .running: .running
        case .starting: .starting
        case .stopped: .stopped
        case .stopping: .stopping
        case .invalid: .invalid
        @unknown default: .unknown
        }
        // Switched off, it reads `invalid` for as long as it is off, and that says nothing
        // about the start that follows.
        invalidSince = status == .invalid && isEnabled ? invalidSince ?? .now : nil
        if status == .running || status == .starting { isRefused = false }

        // A starting filter can read `stopped` or `invalid` between attempts, so only
        // running or a switched-off filter ends the wait.
        if status == .running || !isEnabled {
            if startingSince != nil { startingSince = nil }
        } else if startingSince == nil {
            startingSince = .now
        }
    }
}
