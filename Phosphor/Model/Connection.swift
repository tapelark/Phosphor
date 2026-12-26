import Network
import Observation

/// Whether the device is online.
@Observable
@MainActor
final class Connection {
    private(set) var isOnline = true
    private let monitor = NWPathMonitor()

    func observe() async {
        for await path in monitor {
            isOnline = path.status != .unsatisfied
        }
    }
}
