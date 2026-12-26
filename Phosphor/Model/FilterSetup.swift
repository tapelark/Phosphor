import Foundation
import NetworkExtension
import os
import PhosphorShared

/// Saves a fresh filter configuration and starts the filter. iOS asks the user for
/// permission while it is saved.
@MainActor
enum FilterSetup {
    private static let logger = Logger(subsystem: "com.nestclaw.phosphor", category: "Setup")

    enum Outcome: Equatable {
        case running
        /// Saved, but not running yet. It goes on starting without the app.
        case starting
        /// The user said no.
        case refused
        /// Anything else. The details are in the log.
        case failed
    }

    /// How long to wait for the filter to report that it is running.
    private static let startTimeoutSeconds = 90

    /// `saved` is called once the user has said yes and the configuration is stored, which
    /// is minutes before the filter runs the first time.
    static func run(saved: () -> Void = {}) async -> Outcome {
        FilterPause.clear()

        let pirURL = PIRConfiguration.serverURL

        guard let authToken = PIRConfiguration.authenticationToken else {
            logger.error("This build has no PIR authentication token. Add one to Config/Secrets.xcconfig and rebuild.")
            return .failed
        }

        do {
            // The extension cannot build the Bloom filter within its memory limit,
            // so it must be on disk before the system asks for it.
            let prefilter = try await Task.detached(priority: .userInitiated) {
                let store = FilterListStore()
                try BundledListLoader(store: store).importIfNeeded()
                return try PrefilterStore().rebuild(from: store)
            }.value
            logger.info("Prefilter ready: \(prefilter?.urlCount ?? 0) URLs")

            let manager = NEURLFilterManager.shared

            // Remove any existing invalid configuration first
            do {
                try await manager.loadFromPreferences()
                try await manager.removeFromPreferences()
                logger.info("Removed existing filter configuration")
            } catch {
                logger.error("Could not remove existing configuration: \(describe(error), privacy: .public)")
            }

            // Fresh configuration with HTTPS PIR server
            try await manager.loadFromPreferences()

            try manager.setConfiguration(
                pirServerURL: pirURL,
                pirPrivacyPassIssuerURL: pirURL,
                pirAuthenticationToken: authToken,
                controlProviderBundleIdentifier: PhosphorConstants.filterExtensionBundleID
            )

            manager.localizedDescription = "Phosphor URL Filter"
            manager.isEnabled = true
            manager.shouldFailClosed = false
            manager.prefilterFetchInterval = 86400
            FilterParsing.apply(to: manager)

            try await manager.saveToPreferences()
            logger.info("Saved filter configuration for \(pirURL.absoluteString, privacy: .public)")

            // A save can succeed while the system still rejects the configuration,
            // so confirm it before telling the user they are protected.
            try await manager.loadFromPreferences()
            saved()

            // Parameters cached for a previous server or token keep the filter from
            // starting, so drop them and fetch fresh ones.
            do {
                try await manager.resetPIRCache()
                logger.info("Reset PIR cache")
            } catch {
                logger.error("Resetting PIR cache failed: \(describe(error), privacy: .public)")
            }
            do {
                try await manager.refreshPIRParameters()
                logger.info("Refreshed PIR parameters")
            } catch {
                logger.error("Refreshing PIR parameters failed: \(describe(error), privacy: .public)")
            }

            // A first start is slow: the system fetches Privacy Pass tokens and uploads an
            // evaluation key, and gives up and retries every 10 seconds until that is done.
            var status = await manager.status
            for _ in 0..<startTimeoutSeconds where status != .running {
                try? await Task.sleep(for: .seconds(1))
                status = await manager.status
            }
            logger.info("Filter status after save: \(String(describing: status), privacy: .public), enabled: \(manager.isEnabled)")

            guard manager.isEnabled, status == .running else {
                let reason = await manager.lastDisconnectError
                let details = [
                    "status: \(String(describing: status))",
                    "enabled: \(manager.isEnabled)",
                    "reason: \(reason.map { "\(String(describing: $0)) (\($0.rawValue))" } ?? "none")",
                    "server: \(manager.pirServerURL?.host() ?? "nil")",
                    "provider: \(manager.controlProviderBundleIdentifier ?? "nil")",
                    "app: \(manager.appBundleIdentifier ?? "nil")",
                ].joined(separator: ", ")
                logger.error("Filter not running yet: \(details, privacy: .public)")
                return reason == .configurationPermissionDenied ? .refused : .starting
            }
            return .running
        } catch {
            logger.error("Applying filter configuration failed: \(describe(error), privacy: .public)")
            return isRefusal(error) ? .refused : .failed
        }
    }

    /// Whether iOS turned a save down because the user said no.
    static func isRefusal(_ error: Error) -> Bool {
        (error as? NEURLFilterManager.Error) == .configurationPermissionDenied
    }

    private static func describe(_ error: Error) -> String {
        let nsError = error as NSError
        return "[\(nsError.domain) code=\(nsError.code)] \(nsError.localizedDescription)"
    }
}
